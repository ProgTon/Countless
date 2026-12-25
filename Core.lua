-- Everything that touches the game: events and the /countless command.
local addonName, ns = ...

local PREFIX = "|cff00ff00[Countless]|r "

function ns.Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. msg)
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
  elseif cmd == "minimap" then
    local shown = CountlessDB.settings.minimap.hide
    ns.SetMinimapButtonShown(shown)
    ns.Print("Minimap button " .. (shown and "shown" or "hidden") .. ".")
  elseif cmd == "inspect" or cmd == "compare" then -- "compare": its name until 1.0.0
    ns.CompareWith("target")
  else
    ns.Print("/countless or /cl: open the stats window. Also: inspect (your target), minimap, help")
  end
end
