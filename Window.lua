-- The stats window, laid out like the game's Statistics view: a character picker on top,
-- categories on the left, and on the right sections with one stat per row, value right-aligned.
-- Reads stats through ns.GetStat / ns.GetSince (Metrics.lua); never changes them, except
-- removing a character on request.
local _, ns = ...

local WIDTH, HEIGHT = 640, 440
local LEFT_WIDTH = 160
local ROW_HEIGHT = 20
local TOOLTIP_TOP = 10 -- names shown in a "keyed" stat's tooltip
local GREY = "|cff888888"
-- Marks values from the game's own statistics: the World of Warcraft logo, 2:1 (in game, build 71427).
local GAME_ICON = "Interface\\Glues\\Common\\Glues-WoW-Logo"
local GAME_ICON_HEIGHT, GAME_ICON_WIDTH = 14, 28
local GAME_ICON_TEXT = "|T" .. GAME_ICON .. ":" .. GAME_ICON_HEIGHT .. ":" .. GAME_ICON_WIDTH .. "|t"

local window, scrollFrame, content, pickerButton, removeButton, menu
local categoryButtons = {}
local lines = {} -- reused row frames on the right
local menuButtons = {} -- reused entries of the character menu
local refreshLoop = 0 -- bumped on every show, so only the newest refresh loop keeps running

-- What's shown. selectedChar: a key of CountlessDB.chars, or false for all characters.
local selectedChar, selectedCategory
local removeArmed = false

-- Categories in the order of ns.METRICS, each with its sections and metrics in order.
local function BuildCategories()
  local categories, byName = {}, {}
  for _, metric in ipairs(ns.METRICS) do
    local category = byName[metric.category]
    if not category then
      category = { name = metric.category, sections = {} }
      byName[metric.category] = category
      categories[#categories + 1] = category
    end
    local section = category.sections[#category.sections]
    if not section or section.name ~= metric.section then
      section = { name = metric.section, metrics = {} }
      category.sections[#category.sections + 1] = section
    end
    section.metrics[#section.metrics + 1] = metric
  end
  return categories
end

local categories

local function CharKey()
  if selectedChar == false then
    return nil
  end
  return selectedChar
end

-- The text shown for a stat's value.
function ns.FormatStat(metric, value, holder)
  if value == nil then
    if metric.gameOnly then
      return GREY .. "--|r" -- like the game: no value (yet)
    end
    value = metric.kind == "keyed" and {} or 0
  end
  local text
  if metric.kind == "keyed" then
    text = ns.FormatNumber(ns.CountKeys(value))
  elseif metric.format == "money" then
    text = ns.FormatCoins(value)
  elseif metric.format == "time" then
    text = ns.FormatDuration(value)
  else
    text = ns.FormatNumber(value)
  end
  if holder then
    text = text .. " " .. GREY .. "(" .. holder .. ")|r"
  end
  return text
end

local function ShowStatTooltip(line)
  local metric = line.metric
  if not metric then
    return
  end
  local key = CharKey()
  GameTooltip:SetOwner(line, "ANCHOR_RIGHT")
  GameTooltip:AddLine(metric.label, 1, 1, 1)
  if metric.kind == "keyed" then
    local entries = {}
    for name, count in pairs(ns.GetStat(key, metric.id) or {}) do
      entries[#entries + 1] = { name = name, count = count }
    end
    table.sort(entries, function(a, b)
      if a.count ~= b.count then
        return a.count > b.count
      end
      return a.name < b.name
    end)
    for i = 1, math.min(TOOLTIP_TOP, #entries) do
      GameTooltip:AddDoubleLine(entries[i].name, ns.FormatNumber(entries[i].count), 1, 0.82, 0, 1, 1, 1)
    end
    if #entries > TOOLTIP_TOP then
      GameTooltip:AddLine("and " .. (#entries - TOOLTIP_TOP) .. " more", 0.6, 0.6, 0.6)
    end
  end
  local _, _, fromGame = ns.GetStat(key, metric.id)
  if fromGame then
    GameTooltip:AddLine(GAME_ICON_TEXT .. " Lifetime, from the game's statistics", 0.6, 0.6, 0.6)
  elseif metric.gameOnly then
    GameTooltip:AddLine("From the game's statistics: no value yet", 0.6, 0.6, 0.6)
  end
  if metric.gameOnly then
    GameTooltip:Show()
    return
  end
  local since, latest = ns.GetSince(key, metric.id)
  if since then
    local own = ""
    if fromGame then
      own = ns.FormatStat(metric, (ns.GetOwnStat(key, metric.id))) .. ", "
    end
    GameTooltip:AddLine("Countless: " .. own .. "counted since " .. ns.FormatDate(since), 0.6, 0.6, 0.6)
    if latest and latest > since then
      GameTooltip:AddLine("Some characters started later (up to " .. ns.FormatDate(latest) .. ")", 0.6, 0.6, 0.6)
    end
  end
  GameTooltip:Show()
end

local function HideTooltip()
  GameTooltip:Hide()
end

-- A row on the right: a section header, or a stat with its value right-aligned.
local function GetLine(i)
  local line = lines[i]
  if not line then
    line = CreateFrame("Frame", nil, content)
    line:SetHeight(ROW_HEIGHT)
    line:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(i - 1) * ROW_HEIGHT)
    line:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -(i - 1) * ROW_HEIGHT)
    line:EnableMouse(true)
    line.label = line:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    line.label:SetPoint("LEFT", line, "LEFT", 8, 0)
    line.label:SetJustifyH("LEFT")
    line.value = line:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    line.value:SetPoint("RIGHT", line, "RIGHT", -8, 0)
    line.value:SetJustifyH("RIGHT")
    line.gameIcon = line:CreateTexture(nil, "OVERLAY")
    line.gameIcon:SetTexture(GAME_ICON)
    line.gameIcon:SetSize(GAME_ICON_WIDTH, GAME_ICON_HEIGHT)
    line.gameIcon:SetPoint("LEFT", line.label, "RIGHT", 4, 0)
    line.stripe = line:CreateTexture(nil, "BACKGROUND")
    line.stripe:SetAllPoints(line)
    line.stripe:SetColorTexture(1, 1, 1, 0.04)
    line:SetScript("OnEnter", ShowStatTooltip)
    line:SetScript("OnLeave", HideTooltip)
    lines[i] = line
  end
  line:Show()
  return line
end

local function SetHeader(line, text)
  line.metric = nil
  line.label:SetFontObject("GameFontNormal")
  line.label:SetText(text)
  line.value:SetText("")
  line.gameIcon:Hide()
  line.stripe:Hide()
end

local function SetStat(line, metric, striped)
  line.metric = metric
  line.label:SetFontObject("GameFontHighlightSmall")
  line.label:SetText(metric.label)
  local value, holder, fromGame = ns.GetStat(CharKey(), metric.id)
  line.value:SetText(ns.FormatStat(metric, value, holder))
  line.gameIcon:SetShown(fromGame == true)
  line.stripe:SetShown(striped)
end

local function RefreshStats()
  local category = categories[selectedCategory]
  local n = 0
  for s, section in ipairs(category.sections) do
    if s > 1 then
      n = n + 1
      local spacer = GetLine(n)
      SetHeader(spacer, "")
    end
    n = n + 1
    SetHeader(GetLine(n), section.name)
    for m, metric in ipairs(section.metrics) do
      n = n + 1
      SetStat(GetLine(n), metric, m % 2 == 0)
    end
  end
  for i = n + 1, #lines do
    lines[i]:Hide()
    lines[i].metric = nil
  end
  content:SetHeight(math.max(1, n * ROW_HEIGHT))
end

local function RefreshHeader()
  local text
  if selectedChar == false then
    text = "All characters"
  else
    local char = CountlessDB.chars[selectedChar]
    text = char and ns.ClassColored(char.name or selectedChar, char.class) or "?"
    if selectedChar == ns.charKey then
      text = text .. " " .. GREY .. "(this character)|r"
    end
  end
  pickerButton:SetText(text)
  removeButton:SetShown(selectedChar ~= false and selectedChar ~= ns.charKey)
  removeButton:SetText(removeArmed and "Click again to remove" or "Remove character")
  for i, button in ipairs(categoryButtons) do
    button.selected:SetShown(i == selectedCategory)
  end
end

-- Redraws everything shown. Also adds the session time so far, so time stats are current.
function ns.RefreshWindow()
  if not (window and window:IsShown()) then
    return
  end
  if selectedChar and not CountlessDB.chars[selectedChar] then
    selectedChar = ns.charKey or false
  end
  ns.FlushSession()
  RefreshHeader()
  RefreshStats()
end

-- Character menu ---------------------------------------------------------------------------

local function Select(charKey)
  selectedChar = charKey
  removeArmed = false
  menu:Hide()
  ns.RefreshWindow()
end

-- This character first, then the others by name, then "All characters".
local function MenuEntries()
  local others = {}
  for key in pairs(CountlessDB.chars) do
    if key ~= ns.charKey then
      others[#others + 1] = key
    end
  end
  table.sort(others)
  local entries = {}
  if ns.charKey then
    entries[1] = ns.charKey
  end
  for _, key in ipairs(others) do
    entries[#entries + 1] = key
  end
  entries[#entries + 1] = false
  return entries
end

local function ShowMenu()
  local entries = MenuEntries()
  for i, key in ipairs(entries) do
    local button = menuButtons[i]
    if not button then
      button = CreateFrame("Button", nil, menu)
      button:SetHeight(ROW_HEIGHT)
      button:SetPoint("TOPLEFT", menu, "TOPLEFT", 6, -6 - (i - 1) * ROW_HEIGHT)
      button:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -6, -6 - (i - 1) * ROW_HEIGHT)
      button.text = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      button.text:SetPoint("LEFT", button, "LEFT", 4, 0)
      local highlight = button:CreateTexture(nil, "HIGHLIGHT")
      highlight:SetAllPoints(button)
      highlight:SetColorTexture(1, 1, 1, 0.1)
      button:SetScript("OnClick", function(self)
        Select(self.key)
      end)
      menuButtons[i] = button
    end
    button.key = key
    if key == false then
      button.text:SetText("All characters")
    else
      local char = CountlessDB.chars[key]
      local details = (char.realm or "") .. (char.level and ", level " .. char.level or "")
      button.text:SetText(ns.ClassColored(char.name or key, char.class) .. " " .. GREY .. details .. "|r")
    end
    button:Show()
  end
  for i = #entries + 1, #menuButtons do
    menuButtons[i]:Hide()
  end
  menu:SetHeight(12 + #entries * ROW_HEIGHT)
  menu:Show()
end

local function OnRemoveClick()
  if not removeArmed then
    removeArmed = true
    RefreshHeader()
    -- Disarm after a few seconds, unless something else changed it meanwhile.
    local armedFor = selectedChar
    C_Timer.After(5, function()
      if removeArmed and selectedChar == armedFor then
        removeArmed = false
        if window:IsShown() then
          RefreshHeader()
        end
      end
    end)
    return
  end
  local key = selectedChar
  if ns.RemoveCharacter(key) then
    ns.Print("Removed " .. key .. ".")
  end
  Select(ns.charKey or false)
end

-- Building the window -----------------------------------------------------------------------

local function SavePosition()
  local point, _, relativePoint, x, y = window:GetPoint()
  local saved = CountlessDB.settings.window
  saved.point, saved.relativePoint, saved.x, saved.y = point, relativePoint, x, y
end

local function CreateCategoryButton(i, category)
  local button = CreateFrame("Button", nil, window)
  button:SetSize(LEFT_WIDTH - 12, ROW_HEIGHT + 2)
  button:SetPoint("TOPLEFT", window, "TOPLEFT", 12, -70 - (i - 1) * (ROW_HEIGHT + 4))
  button.selected = button:CreateTexture(nil, "BACKGROUND")
  button.selected:SetAllPoints(button)
  button.selected:SetColorTexture(1, 0.82, 0, 0.2)
  local highlight = button:CreateTexture(nil, "HIGHLIGHT")
  highlight:SetAllPoints(button)
  highlight:SetColorTexture(1, 1, 1, 0.1)
  local text = button:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  text:SetPoint("LEFT", button, "LEFT", 8, 0)
  text:SetText(category.name)
  button:SetScript("OnClick", function()
    selectedCategory = i
    ns.RefreshWindow()
  end)
  return button
end

local function CreateScrollArea()
  local template = ns.Template("UIPanelScrollFrameTemplate")
  scrollFrame = CreateFrame("ScrollFrame", "CountlessWindowScrollFrame", window, template)
  scrollFrame:SetPoint("TOPLEFT", window, "TOPLEFT", LEFT_WIDTH + 12, -70)
  -- The template's scrollbar sits outside the frame on the right: leave room for it.
  scrollFrame:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", template and -34 or -12, 14)
  content = CreateFrame("Frame", nil, scrollFrame)
  content:SetSize(WIDTH - LEFT_WIDTH - (template and 46 or 24), 1)
  scrollFrame:SetScrollChild(content)
  if not template then
    -- No scrollbar: scroll with the mouse wheel.
    scrollFrame:EnableMouseWheel(true)
    scrollFrame:SetScript("OnMouseWheel", function(self, delta)
      local new = self:GetVerticalScroll() - delta * ROW_HEIGHT * 3
      self:SetVerticalScroll(math.max(0, math.min(new, self:GetVerticalScrollRange())))
    end)
  end
end

local function CreateWindow()
  categories = BuildCategories()
  selectedCategory = 1
  if selectedChar == nil then
    selectedChar = ns.charKey or false
  end

  window = ns.CreateBackdropFrame("CountlessWindow", UIParent)
  window:SetSize(WIDTH, HEIGHT)
  local saved = CountlessDB.settings.window
  window:SetPoint(saved.point or "CENTER", UIParent, saved.relativePoint or "CENTER", saved.x or 0, saved.y or 0)
  window:SetFrameStrata("DIALOG")
  window:SetToplevel(true)
  window:SetClampedToScreen(true)
  window:EnableMouse(true)
  window:SetMovable(true)
  window:RegisterForDrag("LeftButton")
  window:SetScript("OnDragStart", window.StartMoving)
  window:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    SavePosition()
  end)
  -- Escape closes it, like the game's own windows (if the client has this list).
  if UISpecialFrames then
    table.insert(UISpecialFrames, "CountlessWindow")
  end

  local title = window:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", window, "TOPLEFT", 16, -14)
  title:SetText("Countless")

  local closeTemplate = ns.Template("UIPanelCloseButton")
  local close
  if closeTemplate then
    close = CreateFrame("Button", nil, window, closeTemplate)
    close:SetScript("OnClick", function()
      window:Hide()
    end)
  else
    close = ns.CreateButton(window, 24, "X", function()
      window:Hide()
    end)
  end
  close:SetPoint("TOPRIGHT", window, "TOPRIGHT", -6, -6)

  pickerButton = ns.CreateButton(window, 220, "", function()
    if menu:IsShown() then
      menu:Hide()
    else
      ShowMenu()
    end
  end)
  pickerButton:SetPoint("TOPLEFT", window, "TOPLEFT", 12, -38)

  removeButton = ns.CreateButton(window, 160, "Remove character", OnRemoveClick)
  removeButton:SetPoint("LEFT", pickerButton, "RIGHT", 8, 0)

  menu = ns.CreateBackdropFrame(nil, window)
  menu:SetWidth(260)
  menu:SetPoint("TOPLEFT", pickerButton, "BOTTOMLEFT", 0, -2)
  menu:SetFrameStrata("FULLSCREEN_DIALOG")
  menu:EnableMouse(true)
  menu:Hide()

  for i, category in ipairs(categories) do
    categoryButtons[i] = CreateCategoryButton(i, category)
  end
  CreateScrollArea()

  window:SetScript("OnShow", function()
    ns.ReadGameStats()
    -- Refresh now, then every second while open (session time and gold keep changing).
    refreshLoop = refreshLoop + 1
    local loop = refreshLoop
    local function Tick()
      if loop == refreshLoop and window:IsShown() then
        ns.RefreshWindow()
        C_Timer.After(1, Tick)
      end
    end
    Tick()
  end)
  window:SetScript("OnHide", function()
    menu:Hide()
    removeArmed = false
  end)
  window:Hide()
end

function ns.ToggleWindow()
  if not window then
    CreateWindow()
  end
  window:SetShown(not window:IsShown())
end

-- For tests: the window's parts.
function ns.GetWindowParts()
  return {
    window = window,
    lines = lines,
    picker = pickerButton,
    menu = menu,
    menuButtons = menuButtons,
    removeButton = removeButton,
    categoryButtons = categoryButtons,
  }
end
