-- The "Stats" button under the game's inspect window. Run from the repo root:
--   lua5.1 tests/test_inspectbutton.lua
local wow = dofile("../wow-addon-kit/testing/wowstub.lua")
local t = wow.runner()
dofile("tests/support/game.lua")

local units = { target = "Player-1-AAAA" }
local realUnitGUID = UnitGUID
function UnitGUID(unit)
  if units[unit] then
    return units[unit]
  end
  return realUnitGUID(unit)
end
local token
function UnitTokenFromGUID()
  return token
end

local ns = wow.loadAddon("Countless")
wow.fire("ADDON_LOADED", "Countless")
wow.fire("PLAYER_LOGIN")

local asked
ns.CompareWith = function(unit)
  asked = unit
end

t.test("no button until the inspect window loads", function()
  t.eq(ns.inspectButton, nil, "not yet")
  InspectFrame = CreateFrame("Frame")
  InspectFrame.HookScript = InspectFrame.SetScript -- the stub has no HookScript
  InspectFrame.unit = "target"
  InspectFrame:Hide()
  wow.fire("ADDON_LOADED", "Blizzard_InspectUI")
  t.eq(ns.inspectButton ~= nil, true, "added")
  t.eq(ns.inspectButton:GetText():find("Stats", 1, true) ~= nil, true, "label")
  t.eq(ns.inspectButton:GetText():find("Media\\icon:", 1, true) ~= nil, true, "icon")
  local first = ns.inspectButton
  wow.fire("ADDON_LOADED", "SomethingElse")
  t.eq(ns.inspectButton, first, "only one")
end)

local function click()
  asked = nil
  ns.inspectButton:GetScript("OnClick")(ns.inspectButton)
  return asked
end

t.test("opens the player the window shows", function()
  InspectFrame:Show()
  t.eq(click(), "target", "the window's unit")
end)

t.test("targeting someone else doesn't swap the player", function()
  units.target = "Player-1-BBBB"
  token = "party1"
  t.eq(click(), "party1", "found through another unit")
  token = nil
  t.eq(click(), nil, "no way to read them")
  t.eq(wow.chat[#wow.chat]:find("Target that player again") ~= nil, true, "says why")
end)

t.test("when the window itself changes player, the button follows", function()
  wow.fire("INSPECT_READY", "Player-1-OTHER")
  t.eq(click(), nil, "someone else's inspect is ignored")
  wow.fire("INSPECT_READY", "Player-1-BBBB")
  t.eq(click(), "target", "follows")
end)

t.test("hidden GUIDs are never compared", function()
  -- Like the game's secrets: comparing two raises an error.
  local secrets = {}
  local meta = {
    __eq = function()
      error("compared a secret")
    end,
  }
  local function secret()
    local value = setmetatable({}, meta)
    secrets[value] = true
    return value
  end
  issecretvalue = function(v)
    return secrets[v] == true
  end
  units.target = secret()
  wow.fire("INSPECT_READY", secret())
  token = nil
  t.eq(click(), nil, "the remembered player can't be confirmed")
  units.target = "Player-1-BBBB"
  wow.fire("INSPECT_READY", secret())
  t.eq(click(), "target", "still the same")
  issecretvalue = nil
end)

t.done()
