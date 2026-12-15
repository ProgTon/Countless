-- Minimap button and display-addon support (Titan Panel, ChocolateBar, ...) through
-- LibDataBroker-1.1 and LibDBIcon-1.0. The libraries are fetched by the CurseForge packager
-- (.pkgmeta externals); without them (e.g. a plain copy of the repo) this file does nothing.
-- Tested in game on WoW Forever: the minimap button and Titan Panel work.
local _, ns = ...

local NAME = "Countless"

local LDB = LibStub and LibStub("LibDataBroker-1.1", true)
local DBIcon = LibStub and LibStub("LibDBIcon-1.0", true)
local dataObject

local function CreateDataObject()
  return LDB:NewDataObject(NAME, {
    type = "data source",
    label = NAME,
    text = NAME,
    icon = "Interface\\Icons\\INV_Misc_QuestionMark", -- or "Interface\\AddOns\\Countless\\logo"
    OnClick = function()
      if ns.ToggleWindow then
        ns.ToggleWindow()
      end
    end,
    OnTooltipShow = function(tooltip)
      tooltip:AddLine("|cff00ff00Countless|r")
      if ns.ToggleWindow then
        tooltip:AddLine("Click: open window.", 0.7, 0.7, 0.7)
      end
    end,
  })
end

-- Call once SavedVariables are loaded (ADDON_LOADED), after ns.InitDB().
function ns.InitBroker()
  if not LDB or dataObject then
    return
  end
  dataObject = CreateDataObject()
  if DBIcon then
    DBIcon:Register(NAME, dataObject, CountlessDB.settings.minimap)
  end
  ns.RefreshBroker()
end

-- Text shown by display addons such as Titan Panel.
function ns.RefreshBroker()
  if dataObject then
    dataObject.text = NAME
  end
end

function ns.HasMinimapButton()
  return DBIcon ~= nil and dataObject ~= nil
end

function ns.SetMinimapButtonShown(shown)
  CountlessDB.settings.minimap.hide = not shown
  if not ns.HasMinimapButton() then
    return
  end
  if shown then
    DBIcon:Show(NAME)
  else
    DBIcon:Hide(NAME)
  end
end
