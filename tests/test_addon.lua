-- Loads Countless in a fake WoW API and checks it starts. Run from the repo root:
--   lua5.1 tests/test_addon.lua
local wow = dofile("../wow-addon-kit/testing/wowstub.lua")
local t = wow.runner()

wow.loadAddon("Countless")
wow.fire("ADDON_LOADED", "Countless")

t.test("SavedVariables get defaults", function()
  t.eq(type(CountlessDB.settings), "table", "settings")
  t.eq(CountlessDB.settings.hideEmpty, false, "hideEmpty")
  t.eq(type(CountlessCharDB), "table", "char db")
end)

t.test("saved values survive a reload", function()
  CountlessDB.settings.hideEmpty = true
  wow.fire("ADDON_LOADED", "Countless") -- already unregistered: nothing changes
  t.eq(CountlessDB.settings.hideEmpty, true, "hideEmpty")
end)

t.test("/countless help lists the commands", function()
  SlashCmdList["COUNTLESS"]("help")
  local line = wow.chat[#wow.chat]
  for _, command in ipairs({ "compare", "minimap", "help" }) do
    t.eq(line:find(command, 1, true) ~= nil, true, command)
  end
  t.eq(line:find("debug", 1, true), nil, "no debug command")
end)

t.test("/cl is a short alias, and /countless minimap toggles the button", function()
  t.eq(SLASH_COUNTLESS2, "/cl", "alias")
  CountlessDB.settings.minimap.hide = false
  SlashCmdList["COUNTLESS"]("minimap")
  t.eq(CountlessDB.settings.minimap.hide, true, "hidden")
  SlashCmdList["COUNTLESS"]("minimap")
  t.eq(CountlessDB.settings.minimap.hide, false, "shown again")
end)

t.done()
