-- "Inspect statistics" in the game's right-click menu on a player, through Menu.ModifyMenu.
-- Anything an addon adds to these menus runs tainted, and other addons have reported broken
-- menus and blocked actions from that (instances, hostile units, the gamepad interface). So
-- this adds one plain button and nothing else, never touches the game's own entries, and adds
-- nothing at all where those reports or the game's secrets apply.
local _, ns = ...

-- Friendly players: your target or focus, party members and raid members' unit frames. Chat
-- names and the friends list give no unit to read from, so they get no entry.
local MENUS = { "MENU_UNIT_PLAYER", "MENU_UNIT_PARTY", "MENU_UNIT_RAID_PLAYER" }

local function Offer(unit)
  if type(unit) ~= "string" or InCombatLockdown() or IsInInstance() then
    return false
  end
  if InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled() then
    return false
  end
  local guid = UnitGUID(unit)
  if not (guid and ns.IsReadable(guid)) then
    return false
  end
  return UnitIsPlayer(unit) and not UnitIsUnit(unit, "player") and not UnitCanAttack("player", unit)
end

local function AddEntry(_, rootDescription, contextData)
  local unit = contextData and contextData.unit
  if not Offer(unit) then
    return
  end
  local guid = UnitGUID(unit)
  rootDescription:CreateButton(ns.ICON_TEXT .. " Inspect statistics", function()
    -- The unit ("target") can be someone else by now.
    if UnitGUID(unit) == guid then
      ns.CompareWith(unit)
    else
      ns.Print("That player is no longer there: open the menu again.")
    end
  end)
end

if Menu and Menu.ModifyMenu then
  for _, tag in ipairs(MENUS) do
    Menu.ModifyMenu(tag, AddEntry)
  end
end
