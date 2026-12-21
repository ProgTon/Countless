-- Everything that touches the game: events and the /countless command.
local addonName, ns = ...

local PREFIX = "|cff00ff00[Countless]|r "

function ns.Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. msg)
end

function ns.Debug(msg)
  if CountlessDB and CountlessDB.settings.debugMode then
    DEFAULT_CHAT_FRAME:AddMessage("|cffff55ff[Countless Debug]|r " .. msg)
  end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")

frame:SetScript("OnEvent", function(self, event, arg1)
  if event == "ADDON_LOADED" and arg1 == addonName then
    ns.InitDB()
    ns.InitBroker()
    self:UnregisterEvent("ADDON_LOADED")
  end
end)

SLASH_COUNTLESS1 = "/countless"
SLASH_COUNTLESS2 = "/cl"
SlashCmdList["COUNTLESS"] = function(msg)
  local cmd = strtrim(msg or ""):lower()
  if cmd == "" then
    ns.ToggleWindow()
  elseif cmd == "debug" then
    local cfg = CountlessDB.settings
    cfg.debugMode = not cfg.debugMode
    ns.Print("Debug " .. (cfg.debugMode and "on" or "off") .. ".")
  elseif cmd == "minimap" then
    local shown = CountlessDB.settings.minimap.hide
    ns.SetMinimapButtonShown(shown)
    ns.Print("Minimap button " .. (shown and "shown" or "hidden") .. ".")
  elseif cmd == "compare" then
    ns.CompareWith("target")
  else
    ns.Print("/countless or /cl: open the stats window. Also: compare (with your target), debug, minimap, help")
  end
end
