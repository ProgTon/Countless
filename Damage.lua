-- Damage, healing and the rest of the game's damage meter (C_DamageMeter): the player's own
-- numbers, added up per character. The combat log is closed to addons, so the meter is the only
-- source. Logic apart from the C_DamageMeter calls; Tracker.lua calls ns.ReadDamageMeter.
--
-- The meter keeps sessions (usually one per fight, but a session can cover several of the
-- player's fights while a group still fights, and a fight may start no new session). So this
-- counts each session's *growth*, not "the current session once per fight": for every session
-- not older than the last one counted, the player's amount now minus what was already counted
-- for that session ID. If an amount is lower than what was counted the meter was reset and the
-- ID reused: all of it is new.
--
-- Remembered in CountlessCharDB.meter = { id = newest session ID counted, counted = { ... } },
-- so a /reload doesn't count the same session again. A reset (DAMAGE_METER_RESET) and a fresh
-- login forget it; at a fresh login the sessions that already exist are marked as counted.
-- DAMAGE_METER_COMBAT_SESSION_UPDATED is never registered (273,246 times in the probe).
local _, ns = ...

ns.DAMAGE = {
  MAX_SPELLS = 100, -- spells kept in "Damage by spell"; a new one drops the lowest
}

-- Metric, Enum.DamageMeterType name and the number it has on Forever (reference).
local TYPES = {
  { "damageDone", "DamageDone", 0 },
  { "healingDone", "HealingDone", 2 },
  { "absorbs", "Absorbs", 4 },
  { "interrupts", "Interrupts", 5 },
  { "dispels", "Dispels", 6 },
  { "damageTaken", "DamageTaken", 7 },
  { "avoidableDamage", "AvoidableDamageTaken", 8 },
}

local pendingBaseline = false -- fresh login: the next read marks existing sessions as counted

local function TypeNumber(entry)
  local enum = Enum and Enum.DamageMeterType
  return enum and enum[entry[2]] or entry[3]
end

-- The player's amount in one session for one type: nil if it can't be read (secret, or an
-- error), 0 if the player isn't in the session.
local function OwnAmount(sessionID, typeNumber)
  local ok, session = pcall(C_DamageMeter.GetCombatSessionFromID, sessionID, typeNumber)
  if not ok or type(session) ~= "table" or type(session.combatSources) ~= "table" then
    return nil
  end
  local unreadable = false
  for _, source in ipairs(session.combatSources) do
    local own = source.isLocalPlayer
    if not ns.IsReadable(own) then
      unreadable = true
    elseif own then
      local total = source.totalAmount
      if ns.IsReadable(total) and type(total) == "number" then
        return total
      end
      return nil
    end
  end
  if unreadable then
    return nil
  end
  return 0
end

-- The player's spells in a session's damage: { spellID = { total, overkill } } as a list of
-- { id, total, overkill } entries, nil if unreadable.
local function OwnSpells(sessionID, typeNumber)
  local guid = UnitGUID("player")
  if not ns.IsReadable(guid) then
    return nil
  end
  local ok, source = pcall(C_DamageMeter.GetCombatSessionSourceFromID, sessionID, typeNumber, guid)
  if not ok or type(source) ~= "table" or type(source.combatSpells) ~= "table" then
    return nil
  end
  return source.combatSpells
end

-- What is new since `before`: the amount now minus what was counted, or all of it after a reset.
local function Growth(before, now)
  if now >= before then
    return now - before
  end
  return now
end

-- Adds to "Damage by spell"; at the cap a new spell drops the lowest one.
local function AddSpellDamage(key, amount)
  local char = ns.char
  local spells = char.stats.spellDamage
  if type(spells) ~= "table" then
    spells = {}
    char.stats.spellDamage = spells
  end
  if spells[key] == nil then
    local count, lowestKey, lowest = 0, nil, nil
    for k, v in pairs(spells) do
      count = count + 1
      if lowest == nil or v < lowest then
        lowestKey, lowest = k, v
      end
    end
    if count >= ns.DAMAGE.MAX_SPELLS then
      spells[lowestKey] = nil
    end
  end
  spells[key] = (spells[key] or 0) + amount
end

-- Reads one session into `counted` (what was counted for it) and, unless `baseline`, adds the
-- growth to the character's stats.
local function ReadSession(sessionID, counted, baseline)
  for _, entry in ipairs(TYPES) do
    local metric = entry[1]
    local now = OwnAmount(sessionID, TypeNumber(entry))
    if now then
      local before = counted[metric] or 0
      counted[metric] = now
      if not baseline then
        local added = Growth(before, now)
        if added > 0 then
          ns.Add(metric, added)
        end
        if metric == "damageDone" then
          ns.SetMax("mostDamageFight", now)
        end
      end
    end
  end
  -- Per spell and overkill, from the damage done.
  local spellList = OwnSpells(sessionID, TypeNumber(TYPES[1]))
  if spellList then
    counted.spells = counted.spells or {}
    local overkill, overkillReadable = 0, true
    for _, spell in ipairs(spellList) do
      local id, total, over = spell.spellID, spell.totalAmount, spell.overkillAmount
      if ns.IsReadable(id) and ns.IsReadable(total) and type(id) == "number" and type(total) == "number" then
        local key = tostring(id)
        local before = counted.spells[key] or 0
        counted.spells[key] = total
        local added = Growth(before, total)
        if not baseline and added > 0 then
          AddSpellDamage(key, added)
        end
      end
      if ns.IsReadable(over) and type(over) == "number" then
        overkill = overkill + over
      else
        overkillReadable = false
      end
    end
    if overkillReadable then
      local before = counted.overkill or 0
      counted.overkill = overkill
      local added = Growth(before, overkill)
      if not baseline and added > 0 then
        ns.Add("overkill", added)
      end
    end
  end
end

-- Session IDs, oldest first. nil if the list can't be read.
local function SessionIDs()
  local ok, sessions = pcall(C_DamageMeter.GetAvailableCombatSessions)
  if not ok or type(sessions) ~= "table" then
    return nil
  end
  local ids = {}
  for _, session in ipairs(sessions) do
    local id = session.sessionID
    if ns.IsReadable(id) and type(id) == "number" then
      ids[#ids + 1] = id
    end
  end
  table.sort(ids)
  return ids
end

-- Forget what was counted (the meter was reset, or a fresh login): the next read starts over.
function ns.ForgetMeter()
  if CountlessCharDB then
    CountlessCharDB.meter = nil
  end
end

-- A fresh login: sessions that already exist are marked as counted at the next read.
function ns.MeterFreshLogin()
  ns.ForgetMeter()
  pendingBaseline = true
end

-- Counts what the damage meter gained since the last read. Safe to call any time and as often
-- as wanted: it adds only growth.
function ns.ReadDamageMeter()
  if not (ns.char and CountlessCharDB and C_DamageMeter and C_DamageMeter.GetAvailableCombatSessions) then
    return
  end
  if InCombatLockdown() then
    return
  end
  if C_DamageMeter.IsDamageMeterAvailable and not C_DamageMeter.IsDamageMeterAvailable() then
    return
  end
  local ids = SessionIDs()
  if not ids then
    return
  end
  local newest = ids[#ids]
  if pendingBaseline then
    pendingBaseline = false
    local counted = {}
    if newest then
      ReadSession(newest, counted, true)
    end
    CountlessCharDB.meter = { id = newest or 0, counted = counted }
    return
  end
  local meter = CountlessCharDB.meter
  if newest and meter and newest < meter.id then
    meter = nil -- the IDs started over: the meter was reset
  end
  local from = meter and meter.id or -1
  for _, id in ipairs(ids) do
    if id >= from then
      local counted = (meter and meter.id == id and meter.counted) or {}
      ReadSession(id, counted, false)
      if id == newest then
        CountlessCharDB.meter = { id = id, counted = counted }
      end
    end
  end
end

-- Reading: names for the spell rows.
function ns.SpellName(key)
  local id = tonumber(key)
  local name = id and C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)
  if ns.IsReadable(name) and type(name) == "string" and name ~= "" then
    return name
  end
  return "Spell " .. tostring(key)
end

-- "Damage by spell" opens to one row per spell, biggest first.
function ns.SpellDamageRows(charKey)
  local entries = {}
  for key, amount in pairs(ns.GetStat(charKey, "spellDamage") or {}) do
    entries[#entries + 1] = { key = key, amount = amount }
  end
  table.sort(entries, function(a, b)
    if a.amount ~= b.amount then
      return a.amount > b.amount
    end
    return a.key < b.key
  end)
  local rows = {}
  for i, entry in ipairs(entries) do
    rows[i] = { label = ns.SpellName(entry.key), value = ns.FormatNumber(entry.amount) }
  end
  return rows
end
