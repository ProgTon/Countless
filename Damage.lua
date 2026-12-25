-- Damage, healing and the rest of the game's damage meter (C_DamageMeter): the player's own
-- numbers, added up per character. The combat log is closed to addons, so the meter is the only
-- source. Logic apart from the C_DamageMeter calls; Tracker.lua calls ns.ReadDamageMeter.
--
-- The meter keeps sessions (usually one per fight, but a session can cover several of the
-- player's fights while a group still fights, and a fight may start no new session). So this
-- counts each session's *growth*, not "the current session once per fight": for every session
-- the meter still lists that isn't done yet, the player's amount now minus what was already
-- counted for that session ID. If an amount is lower than what was counted the meter was reset
-- and the ID reused: all of it is new.
--
-- Remembered in CountlessCharDB.meter (see ns.ReadDamageMeter) for every session the meter still
-- lists, so a /reload or a new login doesn't count a session again (the meter keeps its sessions
-- across logins) and a session that was secret when read is counted later. Only a reset
-- (DAMAGE_METER_RESET, or IDs starting over) forgets it. After a fresh login and until the first
-- fight, sessions Countless hasn't seen are older than the login and are marked as counted; the
-- meter may list them only some time after the login.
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

local pendingBaseline = false -- fresh login, no fight yet: unseen sessions are marked as counted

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

-- The player's spells in a session's damage: the game's list of { spellID, totalAmount,
-- overkillAmount, ... }, nil if unreadable.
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

-- A spell list added up: { ["spell ID"] = amount } and the total overkill. Each is nil if any part
-- of it is hidden.
local function SumSpells(spellList)
  local totals, overkill = {}, 0
  for _, spell in ipairs(spellList) do
    local id, total, over = spell.spellID, spell.totalAmount, spell.overkillAmount
    if totals and ns.IsReadable(id) and ns.IsReadable(total) and type(id) == "number" and type(total) == "number" then
      local key = tostring(id)
      totals[key] = (totals[key] or 0) + total
    else
      totals = nil
    end
    if overkill and ns.IsReadable(over) and type(over) == "number" then
      overkill = overkill + over
    else
      overkill = nil
    end
  end
  return totals, overkill
end

-- Reads one session into `counted` (what was counted for it) and, unless `baseline`, adds the
-- growth to the character's stats. Returns true if everything could be read; what couldn't
-- (secret values) is picked up the next time.
local function ReadSession(sessionID, counted, baseline)
  local complete = true
  local noDamage = false -- the player did no damage in it (a healer)
  for _, entry in ipairs(TYPES) do
    local metric = entry[1]
    local now = OwnAmount(sessionID, TypeNumber(entry))
    if now then
      local before = counted[metric] or 0
      counted[metric] = now
      if metric == "damageDone" and now == 0 then
        noDamage = true
      end
      if not baseline then
        local added = Growth(before, now)
        if added > 0 then
          ns.Add(metric, added)
        end
        if metric == "damageDone" then
          ns.SetMax("mostDamageFight", now)
        end
      end
    else
      complete = false
    end
  end
  -- Per spell and overkill, from the damage done. The list can hold the same spell more than once
  -- (yours and your pet's, told apart by creatureName), so it's added up per spell before it's
  -- compared with what was counted. With anything hidden the whole list waits for the next read: a
  -- partial sum would look like a reset.
  local spellList = OwnSpells(sessionID, TypeNumber(TYPES[1]))
  if spellList then
    local totals, overkill = SumSpells(spellList)
    if totals then
      counted.spells = counted.spells or {}
      for key, total in pairs(totals) do
        local added = Growth(counted.spells[key] or 0, total)
        counted.spells[key] = total
        if not baseline and added > 0 then
          AddSpellDamage(key, added)
        end
      end
    end
    if overkill then
      local added = Growth(counted.overkill or 0, overkill)
      counted.overkill = overkill
      if not baseline and added > 0 then
        ns.Add("overkill", added)
      end
    end
    if not (totals and overkill) then
      complete = false
    end
  elseif not noDamage then
    complete = false -- with no damage, no spells is the whole answer
  end
  return complete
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

-- Forget what was counted (the meter was reset): the next read starts over.
function ns.ForgetMeter()
  if CountlessCharDB then
    CountlessCharDB.meter = nil
  end
end

-- A fresh login: until the first fight, sessions not seen before are marked as counted. What
-- was counted earlier is kept.
function ns.MeterFreshLogin()
  pendingBaseline = true
end

-- A fight began: sessions that appear from now on are new.
function ns.MeterFightStarted()
  pendingBaseline = false
end

-- Counts what the damage meter gained since the last read. Safe to call any time and as often
-- as wanted: it adds only growth.
--
-- CountlessCharDB.meter = { top = highest session ID seen, sessions = { [id] = counted } }.
-- Every session the meter still lists is remembered with what was counted for it. A session
-- that couldn't be read completely (secret values) is read again next time, so no fight is
-- lost; one that was read completely and isn't the newest any more is done and never read again.
-- A `baseline` session existed before this login: its amounts are only marked as counted, and
-- stay so until it could be read completely once.
function ns.ReadDamageMeter()
  if not (ns.char and CountlessCharDB and C_DamageMeter and C_DamageMeter.GetAvailableCombatSessions) then
    return
  end
  if C_DamageMeter.IsDamageMeterAvailable and not C_DamageMeter.IsDamageMeterAvailable() then
    return
  end
  local ids = SessionIDs()
  -- An empty list says nothing: right after a login the meter may not list its sessions yet, and
  -- forgetting them would count them again. A real reset is DAMAGE_METER_RESET.
  if not ids or #ids == 0 then
    return
  end
  local meter = CountlessCharDB.meter
  if type(meter) ~= "table" or type(meter.sessions) ~= "table" then
    meter = { top = 0, sessions = {} }
    CountlessCharDB.meter = meter
  end
  local newest = ids[#ids]
  if newest < (meter.top or 0) then
    meter = { top = 0, sessions = {} } -- the IDs started over: the meter was reset
    CountlessCharDB.meter = meter
  end
  local sessions = meter.sessions
  local unseen = {}
  if pendingBaseline then
    for _, id in ipairs(ids) do
      if not sessions[id] then
        sessions[id] = { baseline = true }
        unseen[id] = true
      end
    end
  end
  if InCombatLockdown() then
    return -- the amounts are secret: the list was enough to mark old sessions
  end
  local seen = {}
  for _, id in ipairs(ids) do
    seen[id] = true
    local counted = sessions[id]
    if not counted then
      counted = {}
      sessions[id] = counted
    end
    -- Before the first fight a session counted earlier is left alone: its amounts may not be
    -- loaded yet, and reading too little would look like a reset.
    if not counted.done and (not pendingBaseline or unseen[id] or counted.baseline) then
      if ReadSession(id, counted, counted.baseline) then
        counted.baseline = nil
        if id ~= newest then
          -- Finished: keep only that it is (the per-spell amounts take the most room).
          sessions[id] = { done = true }
        end
      end
    end
  end
  for id in pairs(sessions) do
    if not seen[id] then
      sessions[id] = nil -- the meter dropped that session
    end
  end
  if newest > (meter.top or 0) then
    meter.top = newest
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
