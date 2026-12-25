-- A "Stats" button with Countless's icon under the game's inspect window: opens Countless on
-- the player that window shows. Bottom left, because other addons (Forever IRS) put their own
-- button at the bottom right.
local _, ns = ...

local button, shownGUID

-- Remembers who the window shows, so a later target change can't swap the player.
local function Remember(guid)
  if guid then
    shownGUID = guid
  end
end

-- nil when the game hides it: a secret GUID raises an error if compared.
local function CurrentGUID()
  local unit = InspectFrame.unit
  local guid = unit and UnitGUID(unit)
  if guid and ns.IsReadable(guid) then
    return guid
  end
end

local function OnClick()
  local unit = InspectFrame.unit
  if shownGUID and CurrentGUID() ~= shownGUID then
    unit = UnitTokenFromGUID and UnitTokenFromGUID(shownGUID)
    if not unit then
      ns.Print("Target that player again, then click Stats.")
      return
    end
  end
  ns.CompareWith(unit)
end

local frame = CreateFrame("Frame")

local function Attach()
  if button or not InspectFrame then
    return
  end
  frame:UnregisterEvent("ADDON_LOADED")
  button = ns.CreateButton(InspectFrame, 90, ns.ICON_TEXT .. " Stats", OnClick)
  button:SetPoint("TOPLEFT", InspectFrame, "BOTTOMLEFT", 8, 1)
  ns.inspectButton = button -- for tests
  InspectFrame:HookScript("OnShow", function()
    shownGUID = nil
    Remember(CurrentGUID())
  end)
  if InspectFrame:IsShown() then
    Remember(CurrentGUID())
  end
  -- The window can change player while open: its data for the new one arrives with this.
  frame:RegisterEvent("INSPECT_READY")
end

frame:SetScript("OnEvent", function(_, event, arg1)
  if event == "INSPECT_READY" then
    if InspectFrame:IsShown() and ns.IsReadable(arg1) and arg1 == CurrentGUID() then
      Remember(arg1)
    end
  else
    Attach()
  end
end)

-- The inspect window (Blizzard_InspectUI) is loaded the first time it's opened.
frame:RegisterEvent("ADDON_LOADED")
Attach()
