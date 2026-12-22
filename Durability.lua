-- Durability lost and items broken, from the equipped items' durability. UPDATE_INVENTORY_DURABILITY
-- fires for every change, so Tracker.lua only schedules one look after a second; this file does the
-- looking. An item counts only while the same item sits in the slot: a swapped item, a repair (the
-- number goes up) and the first look after a login only remember.
local _, ns = ...

ns.DURABILITY = {
  FIRST_SLOT = 1,
  LAST_SLOT = 19,
}

local function Hidden(v)
  return v ~= nil and not ns.IsReadable(v)
end

local last = {} -- [slot] = { id, durability } at the last look

function ns.DurabilityLook()
  if type(GetInventoryItemDurability) ~= "function" or type(GetInventoryItemID) ~= "function" then
    return
  end
  for slot = ns.DURABILITY.FIRST_SLOT, ns.DURABILITY.LAST_SLOT do
    local okId, id = pcall(GetInventoryItemID, "player", slot)
    local okDur, current = pcall(GetInventoryItemDurability, slot)
    local before = last[slot]
    -- A hidden value keeps what was remembered, so a loss behind it is still counted later. Only an
    -- empty slot or an item without durability (nil) forgets.
    if not (Hidden(id) or Hidden(current)) then
      if okId and okDur and type(id) == "number" and type(current) == "number" then
        if before and before.id == id and current < before.durability then
          ns.Add("durabilityLost", before.durability - current)
          if current <= 0 then
            ns.Add("itemsBroken")
          end
        end
        last[slot] = { id = id, durability = current }
      else
        last[slot] = nil
      end
    end
  end
end

-- Forgets what was seen (tests).
function ns.ForgetDurability()
  last = {}
end
