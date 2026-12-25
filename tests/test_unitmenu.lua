-- "Inspect statistics" in the game's right-click menu on a player. Run from the repo root:
--   lua5.1 tests/test_unitmenu.lua
local wow = dofile("../wow-addon-kit/testing/wowstub.lua")
local t = wow.runner()
dofile("tests/support/game.lua")

local menus = {}
Menu = {
  ModifyMenu = function(tag, callback)
    menus[tag] = callback
  end,
}

local target, combat, instance, gamepad
local function reset()
  target = { guid = "Player-1-AAAA", player = true, self = false, hostile = false }
  combat, instance, gamepad = false, false, false
end
reset()
function InCombatLockdown()
  return combat
end
function IsInInstance()
  return instance
end
InputUtil = {
  IsGamepadUIEnabled = function()
    return gamepad
  end,
}
function UnitIsPlayer()
  return target.player
end
function UnitIsUnit()
  return target.self
end
function UnitCanAttack()
  return target.hostile
end
local realUnitGUID = UnitGUID
function UnitGUID(unit)
  if unit == "target" then
    return target.guid
  end
  return realUnitGUID(unit)
end

local ns = wow.loadAddon("Countless")
wow.fire("ADDON_LOADED", "Countless")
wow.fire("PLAYER_LOGIN")

local asked
ns.CompareWith = function(unit)
  asked = unit
end

-- Opens a menu and returns the buttons added to it.
local function open(tag, data)
  local buttons = {}
  local root = {
    CreateButton = function(_, text, click)
      buttons[#buttons + 1] = { text = text, click = click }
    end,
  }
  menus[tag](nil, root, data)
  return buttons
end

t.test("player, party and raid menus get one button with the icon", function()
  reset()
  for _, tag in ipairs({ "MENU_UNIT_PLAYER", "MENU_UNIT_PARTY", "MENU_UNIT_RAID_PLAYER" }) do
    local buttons = open(tag, { unit = "target" })
    t.eq(#buttons, 1, tag)
    t.eq(buttons[1].text:find("Inspect statistics", 1, true) ~= nil, true, "label")
    t.eq(buttons[1].text:find("Media\\icon:", 1, true) ~= nil, true, "icon")
  end
  t.eq(menus.MENU_UNIT_ENEMY_PLAYER, nil, "no enemy menu")
  t.eq(menus.MENU_UNIT_FRIEND, nil, "no chat or friends menu")
end)

t.test("nothing is added where it can't work or isn't safe", function()
  local function count(why, change, data)
    reset()
    change()
    t.eq(#open("MENU_UNIT_PLAYER", data or { unit = "target" }), 0, why)
  end
  count("combat", function() combat = true end)
  count("instance", function() instance = true end)
  count("gamepad", function() gamepad = true end)
  count("creature", function() target.player = false end)
  count("yourself", function() target.self = true end)
  count("hostile", function() target.hostile = true end)
  count("no GUID", function() target.guid = nil end)
  count("no unit", function() end, {})
end)

t.test("clicking inspects, unless the unit is someone else by now", function()
  reset()
  local button = open("MENU_UNIT_PLAYER", { unit = "target" })[1]
  asked = nil
  button.click()
  t.eq(asked, "target", "inspects")
  asked = nil
  target.guid = "Player-1-BBBB"
  button.click()
  t.eq(asked, nil, "not the other player")
  t.eq(wow.chat[#wow.chat]:find("no longer there") ~= nil, true, "says why")
end)

t.done()
