-- The stats window, styled like the game's Achievements > Statistics window: a character
-- picker on top, bronze category buttons on parchment on the left, and on the right banner
-- section headers over striped stat rows, value right-aligned. Every stat row expands to show
-- each character's value. Reads stats through ns.GetStat / ns.GetSince (Metrics.lua); never
-- changes them, except removing a character on request.
local _, ns = ...

local WIDTH, HEIGHT = 720, 588 -- 588: room for 16 category buttons (Summary, 13, Hardcore, Coming next)
local INSET = 24 -- inside the wood border
local TOP = 66 -- below the title and the character picker
local LEFT_WIDTH = 190
local ROW_HEIGHT = 24 -- stat rows, like the game's
local MENU_ROW_HEIGHT = 20
local SEARCH_HEIGHT = 28 -- the search box above the categories
-- The category list: between the search box and the "Hide stats with no value" checkbox. More
-- categories than fit scroll with the mouse wheel; they never reach the checkbox.
local CATEGORY_STEP = ROW_HEIGHT + 2
local CATEGORY_ART_BELOW = 8 -- the button art hangs below the button (Category-Background)
local CHECK_BOTTOM, CHECK_HEIGHT = INSET + 10, 20
local CATEGORY_TOP = TOP + 8 + SEARCH_HEIGHT
local CATEGORY_BOTTOM = CHECK_BOTTOM + CHECK_HEIGHT + 6
local SEARCH_MAX_LETTERS = 40
-- The character picker grows with its text, up to where the window title starts; longer names
-- are cut off with "...". The menu grows with its widest row.
local PICKER_MIN_WIDTH, PICKER_MAX_WIDTH, PICKER_PADDING = 200, 270, 30
local MENU_MIN_WIDTH = 260
local MENU_MAX_ROWS = 16 -- more entries scroll (mouse wheel or the arrows)
local MENU_ARROW_SIZE = 16
local MENU_INDENT = 16 -- characters under their ruleset's header
local GOLD = "|cffffd100" -- gold, like the game's headers
local CHILD_INDENT = 34 -- a character's row under an expanded stat
local TOOLTIP_TOP = 10 -- names shown in a "keyed" stat's tooltip
local GREY = "|cff888888"
-- Pale grey for side notes on the parchment (rulesets, realms, the empty summary tiles): the
-- darker GREY is hard to read there (owner, 2026-12-19).
local SOFT = "|cffd8d0c0"
-- Marks values from the game's own statistics: the World of Warcraft logo, 2:1 (in game, build 71427).
local GAME_ICON = "Interface\\Glues\\Common\\Glues-WoW-Logo"
local GAME_ICON_HEIGHT, GAME_ICON_WIDTH = 14, 28
local GAME_ICON_TEXT = "|T" .. GAME_ICON .. ":" .. GAME_ICON_HEIGHT .. ":" .. GAME_ICON_WIDTH .. "|t"

-- A character's name in its class colour, with its ruleset in pale grey: "Name Surname (Normal)".
-- nameOnly leaves the ruleset out (the picker button: the menu below it shows the ruleset).
local function CharacterName(key, nameOnly)
  local char = ns.LookupChar(key)
  if not char then
    return tostring(key)
  end
  local text = ns.ClassColored(char.name or key, char.class)
  if char.ruleset and not nameOnly then
    text = text .. " " .. SOFT .. "(" .. char.ruleset .. ")|r"
  end
  return text
end

-- The game's Achievements window art (Blizzard_AchievementUI), referenced by path.
local STAR = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1" -- the yellow star raid marker
local ART = "Interface\\AchievementFrame\\UI-Achievement-"
local STAT_BUTTONS = ART .. "Stat-Buttons" -- header banner and the two row stripes
local PLUS_MINUS = ART .. "PlusMinus"
local BACKGROUND_ATLAS = "UI-Background-Rock-Brown"

local inspectButton -- "Inspect target", at the top right
local window, scrollFrame, content, pickerButton, removeButton, menu, searchBox, hideEmptyCheck, summaryButton
local hardcoreButton, comingButton -- the two buttons after the real categories
local summary -- the summary page: { frame, tagline, teaser, shift, tiles = { ... }, countsTitle, counts = { ... } }
local coming -- the "Coming next" page: { frame, boxes = { ... } }
local RefreshSummary -- defined with the summary page, below
local categoryButtons = {}
local lines = {} -- reused row frames on the right
local menuButtons = {} -- reused entries of the character menu
local menuEntries, menuOffset = {}, 0 -- the menu's entries, and how many are scrolled past
local categoryList -- the scroll frame holding the category buttons
local refreshLoop = 0 -- bumped on every show, so only the newest refresh loop keeps running

-- What's shown. selectedChar: a key of CountlessDB.chars, or false for all characters.
-- selectedCategory: an index into categories, SUMMARY for the summary page, or COMING for the
-- "Coming next" page.
local SUMMARY = 0
local COMING = -1
local selectedChar, selectedCategory
local removeArmed = false
local expanded = {} -- [metric id] = true while its per-character rows are shown
local searchText = "" -- lowercased and trimmed; "" when not searching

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

-- Whether a stat has a value for a character (charKey nil: any character): the game has one,
-- or Countless has started counting it (then a missing count is 0). Without one it shows "--".
function ns.HasValue(charKey, metric, value)
  if value ~= nil then
    return true
  end
  if metric.gameOnly or metric.noZero then
    return false
  end
  return ns.GetSince(charKey, metric.id) ~= nil
end

-- The text shown for a stat's value. noValue: show "--" (see ns.HasValue).
function ns.FormatStat(metric, value, holder, noValue)
  if value == nil then
    if metric.gameOnly or noValue then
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
  elseif metric.format == "distance" then
    text = ns.FormatNumber(math.floor(value + 0.5)) .. " yd"
  elseif metric.format == "decimal" then
    text = string.format("%.1f", value)
  else
    text = ns.FormatNumber(value)
  end
  if holder then
    text = text .. " " .. SOFT .. "(" .. holder .. ")|r"
  end
  return text
end

-- Summary page ---------------------------------------------------------------------------

-- The stats the summary shows, chosen by the player (right-click a stat), saved account-wide.
-- There are two sets: your own, and one for players you inspect, which can only hold stats the
-- game has for them (ns.IsInspectable). Until the player changes a set, its default. Unknown
-- IDs (a metric removed later) are skipped.
local SUMMARY_MAX = 8
local SUMMARY_SETS = {
  own = {
    setting = "summary",
    default = {
      "sessionTime", "levelUps", "questsCompleted", "deaths", "zones", "fights", "mostMoney", "jumps",
    },
  },
  inspect = {
    setting = "inspectSummary",
    default = {
      "kills", "deaths", "questsCompleted", "mostMoney", "killingBlows", "bossKills", "flights", "hearthstones",
    },
  },
}

-- The chosen metric IDs (a list, in order), for inspected players if inspect. Never nil.
function ns.SummaryIDs(inspect)
  local set = SUMMARY_SETS[inspect and "inspect" or "own"]
  return CountlessDB.settings[set.setting] or set.default
end

local function Inspecting()
  return selectedChar == ns.COMPARED_KEY
end

local function SummaryIndex(id)
  for i, chosen in ipairs(ns.SummaryIDs(Inspecting())) do
    if chosen == id then
      return i
    end
  end
end

-- Adds a stat to a summary set, or removes it if it's there. Returns false if it's full.
function ns.ToggleSummary(id, inspect)
  local ids = {}
  for _, chosen in ipairs(ns.SummaryIDs(inspect)) do
    if ns.METRIC_BY_ID[chosen] then -- drop IDs of metrics that no longer exist
      ids[#ids + 1] = chosen
    end
  end
  local at
  for i, chosen in ipairs(ids) do
    if chosen == id then
      at = i
    end
  end
  if at then
    table.remove(ids, at)
  elseif #ids >= SUMMARY_MAX then
    return false
  elseif inspect and not (ns.METRIC_BY_ID[id] and ns.IsInspectable(ns.METRIC_BY_ID[id])) then
    return true -- nothing to add: the window doesn't show such a stat while inspecting
  else
    ids[#ids + 1] = id
  end
  CountlessDB.settings[SUMMARY_SETS[inspect and "inspect" or "own"].setting] = ids
  return true
end

-- How many metrics there are: in total, counted by Countless itself, and with a value from
-- the game (its statistics, /played, the character's level). A metric can be both.
function ns.MetricCounts()
  local total, own, game = 0, 0, 0
  for _, metric in ipairs(ns.METRICS) do
    total = total + 1
    if not metric.gameOnly then
      own = own + 1
    end
    if metric.gameOnly or metric.game or metric.gameSource then
      game = game + 1
    end
  end
  return total, own, game
end

-- A row's tooltip: for the character the row shows (a per-character row), else the picker's.
local function ShowStatTooltip(line)
  local metric = line.metric
  if not metric then
    return
  end
  if line.detail then
    -- A row under an opened one: a number or range of /roll, a level.
    GameTooltip:SetOwner(line, "ANCHOR_RIGHT")
    GameTooltip:AddLine(line.detail.label, 1, 1, 1)
    for _, pair in ipairs(line.detail.tooltip or {}) do
      GameTooltip:AddDoubleLine(pair[1], pair[2], 1, 0.82, 0, 1, 1, 1)
    end
    if line.detail.tooltip then
      GameTooltip:Show()
    else
      GameTooltip:Hide()
    end
    return
  end
  local key
  if line.charKey then
    key = line.charKey
  else
    key = CharKey()
  end
  GameTooltip:SetOwner(line, "ANCHOR_RIGHT")
  GameTooltip:AddLine(metric.label, 1, 1, 1)
  if line.charKey then
    GameTooltip:AddLine(CharacterName(key))
  elseif line.holder then
    GameTooltip:AddLine("Character: " .. line.holder, 1, 1, 1)
  end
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
      local count = metric.format == "time" and ns.FormatDuration(entries[i].count) or ns.FormatNumber(entries[i].count)
      local name = entries[i].name
      if type(metric.nameFormat) == "function" then
        name = metric.nameFormat(name)
      elseif metric.nameFormat then
        name = metric.nameFormat:format(name)
      end
      GameTooltip:AddDoubleLine(name, count, 1, 0.82, 0, 1, 1, 1)
    end
    if #entries > TOOLTIP_TOP then
      GameTooltip:AddLine("and " .. (#entries - TOOLTIP_TOP) .. " more", 0.6, 0.6, 0.6)
    end
  end
  if key == ns.COMPARED_KEY then
    -- Another player: only the game's statistics, and yours to compare with.
    local value = ns.GetStat(key, metric.id)
    GameTooltip:AddLine(GAME_ICON_TEXT .. " From the game's statistics", 0.6, 0.6, 0.6)
    local mine, _, mineFromGame = ns.GetStat(ns.charKey, metric.id)
    GameTooltip:AddLine("You: " .. ns.FormatStat(metric, mine, nil, not ns.HasValue(ns.charKey, metric, mine))
      .. (mineFromGame and " " .. GAME_ICON_TEXT or ""), 1, 1, 1)
    if metric.language == "english" and not ns.IsEnglishClient() then
      GameTooltip:AddLine("Not read in your game client's language: needs English", 1, 0.3, 0.3, true)
    elseif value == nil then
      GameTooltip:AddLine("No value for this player", 0.6, 0.6, 0.6)
    end
    if not line.charKey then
      GameTooltip:AddLine(SummaryIndex(metric.id) and "Right-click to remove from the Dashboard"
        or "Right-click to show on the Dashboard", 0, 1, 0)
    end
    GameTooltip:Show()
    return
  end
  local _, _, fromGame = ns.GetStat(key, metric.id)
  if fromGame then
    local source = metric.gameSource or "the game's statistics"
    GameTooltip:AddLine(GAME_ICON_TEXT .. " Lifetime, from " .. source, 0.6, 0.6, 0.6)
  elseif metric.gameOnly then
    GameTooltip:AddLine("From the game's statistics: no value yet", 0.6, 0.6, 0.6)
  end
  if not metric.gameOnly then
    local since, latest = ns.GetSince(key, metric.id)
    if since then
      local own = ""
      if fromGame then
        own = ns.FormatStat(metric, (ns.GetOwnStat(key, metric.id))) .. ", "
      end
      local coverage = ns.GetCoverage(key, metric.id)
      if coverage then
        coverage = " (" .. ns.FormatCoverage(coverage) .. " of played time)"
      end
      GameTooltip:AddLine("Countless: " .. own .. "counted since " .. ns.FormatDate(since) .. (coverage or ""),
        0.6, 0.6, 0.6, true)
      if latest and latest > since then
        GameTooltip:AddLine("Some characters started later (up to " .. ns.FormatDate(latest) .. ")", 0.6, 0.6, 0.6)
      end
    end
    if not since and not fromGame then
      GameTooltip:AddLine("Countless: not counted yet (no login since this stat was added)", 0.6, 0.6, 0.6)
    end
  end
  if metric.language == "english" then
    if ns.IsEnglishClient() then
      GameTooltip:AddLine("English game client only", 0.6, 0.6, 0.6)
    else
      GameTooltip:AddLine("Not counted in your game client's language: needs English", 1, 0.3, 0.3, true)
    end
  elseif metric.language == "names" then
    GameTooltip:AddLine("Names are in your game client's language; switching language starts new entries",
      0.6, 0.6, 0.6, true)
  end
  if metric.note then
    GameTooltip:AddLine(metric.note, 0.6, 0.6, 0.6, true)
  end
  if line.canExpand and metric.details then
    GameTooltip:AddLine(expanded[metric.id] and "Click to close" or "Click to open", 0, 1, 0)
  elseif line.canExpand then
    GameTooltip:AddLine(expanded[metric.id] and "Click to hide the characters" or "Click to compare characters",
      0, 1, 0)
  end
  if not line.charKey then
    GameTooltip:AddLine(SummaryIndex(metric.id) and "Right-click to remove from the Dashboard"
      or "Right-click to show on the Dashboard", 0, 1, 0)
  end
  GameTooltip:Show()
end

local function HideTooltip()
  GameTooltip:Hide()
end

-- Stat rows -----------------------------------------------------------------------------------

local function OnLineClick(line, button)
  if button == "RightButton" then
    if line.metric and not line.charKey and not line.detail then
      if ns.ToggleSummary(line.metric.id, Inspecting()) then
        ns.RefreshWindow()
      else
        ns.Print("The Dashboard shows at most " .. SUMMARY_MAX .. " stats. Right-click one there to remove it.")
      end
      if GameTooltip:IsOwned(line) then
        ShowStatTooltip(line)
      end
    end
    return
  end
  if line.canExpand then
    expanded[line.metric.id] = not expanded[line.metric.id] or nil
    ns.RefreshWindow()
    if GameTooltip:IsOwned(line) then
      ShowStatTooltip(line)
    end
  end
end

-- A texture from UI-Achievement-Stat-Buttons with the given texture coordinates.
local function StatButtonsTexture(line, left, right, top, bottom)
  local tex = line:CreateTexture(nil, "BACKGROUND")
  tex:SetTexture(STAT_BUTTONS)
  tex:SetTexCoord(left, right, top, bottom)
  return tex
end

-- A row on the right: a section header (banner with a centred title), a stat (label left,
-- value right, +/- to expand), or one character's value under an expanded stat.
local function GetLine(i)
  local line = lines[i]
  if not line then
    line = CreateFrame("Button", nil, content)
    line:SetHeight(ROW_HEIGHT)
    line:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(i - 1) * ROW_HEIGHT)
    line:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -(i - 1) * ROW_HEIGHT)
    -- Section header: the banner, as in the game's AchievementStatTemplate.
    line.bannerLeft = StatButtonsTexture(line, 0, 0.08984375, 0, 0.1796875)
    line.bannerLeft:SetSize(23, 23)
    line.bannerLeft:SetPoint("BOTTOMLEFT", line, "BOTTOMLEFT", 0, -1)
    line.bannerRight = StatButtonsTexture(line, 0.91015625, 1, 0, 0.1796875)
    line.bannerRight:SetSize(23, 23)
    line.bannerRight:SetPoint("BOTTOMRIGHT", line, "BOTTOMRIGHT", 0, -1)
    line.bannerMiddle = StatButtonsTexture(line, 0.08984375, 0.91015625, 0, 0.1796875)
    line.bannerMiddle:SetHeight(23)
    line.bannerMiddle:SetPoint("TOPLEFT", line.bannerLeft, "TOPRIGHT")
    line.bannerMiddle:SetPoint("TOPRIGHT", line.bannerRight, "TOPLEFT")
    line.title = line:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    line.title:SetPoint("CENTER", line, "CENTER", 0, 0)
    -- Stat row: a stripe, set per row (light or dark).
    line.stripe = line:CreateTexture(nil, "BACKGROUND")
    line.stripe:SetTexture(STAT_BUTTONS)
    line.stripe:SetAllPoints(line)
    -- Per-character row: a darker band; gold for the character being viewed.
    line.band = line:CreateTexture(nil, "BACKGROUND")
    line.band:SetAllPoints(line)
    line.toggle = line:CreateTexture(nil, "ARTWORK")
    line.toggle:SetTexture(PLUS_MINUS)
    line.toggle:SetSize(15, 15)
    line.toggle:SetPoint("LEFT", line, "LEFT", 5, 0)
    line.label = line:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    line.label:SetJustifyH("LEFT")
    line.value = line:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    line.value:SetPoint("RIGHT", line, "RIGHT", -8, 0)
    line.value:SetJustifyH("RIGHT")
    line.gameIcon = line:CreateTexture(nil, "OVERLAY")
    line.gameIcon:SetTexture(GAME_ICON)
    line.gameIcon:SetSize(GAME_ICON_WIDTH, GAME_ICON_HEIGHT)
    -- After the name of a stat that's on the Dashboard.
    line.star = line:CreateTexture(nil, "OVERLAY")
    line.star:SetTexture(STAR)
    line.star:SetSize(12, 12)
    line.star:SetPoint("LEFT", line.label, "RIGHT", 4, 0)
    line:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    line:SetScript("OnClick", OnLineClick)
    line:SetScript("OnEnter", ShowStatTooltip)
    line:SetScript("OnLeave", HideTooltip)
    lines[i] = line
  end
  line:Show()
  return line
end

local function ShowBanner(line, shown)
  line.bannerLeft:SetShown(shown)
  line.bannerMiddle:SetShown(shown)
  line.bannerRight:SetShown(shown)
  line.title:SetShown(shown)
end

local function PlaceLabel(line, x)
  line.label:ClearAllPoints()
  line.label:SetPoint("LEFT", line, "LEFT", x, 0)
end

-- Shows or hides a row's star; the game's logo goes after the star when both show.
local function SetStar(line, shown)
  line.star:SetShown(shown)
  line.gameIcon:ClearAllPoints()
  line.gameIcon:SetPoint("LEFT", shown and line.star or line.label, "RIGHT", 4, 0)
end

local function SetHeader(line, text)
  line.metric, line.charKey, line.canExpand, line.viewed, line.detail = nil, nil, false, nil, nil
  ShowBanner(line, true)
  line.title:SetText(text)
  line.label:SetText("")
  line.value:SetText("")
  SetStar(line, false)
  line.gameIcon:Hide()
  line.stripe:Hide()
  line.band:Hide()
  line.toggle:Hide()
end

-- Every other row light, like the game's (UI-Achievement-Stat-Buttons stripes).
local function SetStripe(stripe, light)
  if light then
    stripe:SetTexCoord(0, 1, 0.1875, 0.3671875)
    stripe:SetBlendMode("BLEND")
    stripe:SetAlpha(1)
  else
    stripe:SetTexCoord(0, 1, 0.375, 0.5390625)
    stripe:SetBlendMode("ADD")
    stripe:SetAlpha(0.5)
  end
  stripe:Show()
end

-- A line of grey text in the middle, when there are no rows to show.
local function SetMessage(line, text)
  SetHeader(line, GREY .. text .. "|r")
  ShowBanner(line, false)
  line.title:Show()
end

local function SetStat(line, metric, light, canExpand, value, holder, fromGame, noValue)
  line.metric, line.charKey, line.canExpand, line.viewed, line.detail = metric, nil, canExpand, nil, nil
  ShowBanner(line, false)
  line.band:Hide()
  SetStripe(line.stripe, light)
  if canExpand then
    -- Plus to expand, minus to collapse (UI-Achievement-PlusMinus).
    if expanded[metric.id] then
      line.toggle:SetTexCoord(0.5, 1, 0, 0.25)
    else
      line.toggle:SetTexCoord(0, 0.5, 0, 0.25)
    end
    line.toggle:Show()
    PlaceLabel(line, 24)
  else
    line.toggle:Hide()
    PlaceLabel(line, 8)
  end
  line.label:SetText(metric.label)
  line.value:SetText(ns.FormatStat(metric, value, holder, noValue))
  SetStar(line, SummaryIndex(metric.id) ~= nil)
  line.gameIcon:SetShown(fromGame == true)
end

local function SetCharacterLine(line, metric, entry)
  line.metric, line.charKey, line.canExpand, line.detail = metric, entry.key, false, nil
  ShowBanner(line, false)
  line.stripe:Hide()
  line.toggle:Hide()
  line.viewed = entry.key == selectedChar
  if line.viewed then
    line.band:SetColorTexture(1, 0.82, 0, 0.3)
  else
    line.band:SetColorTexture(0, 0, 0, 0.35)
  end
  line.band:Show()
  PlaceLabel(line, CHILD_INDENT)
  line.label:SetText(entry.name)
  line.value:SetText(ns.FormatStat(metric, entry.value, nil, entry.noValue))
  SetStar(line, false)
  line.gameIcon:SetShown(entry.fromGame == true)
end

-- One of a metric's own rows (a rolled number, a level, a death, a spell), indented like a character's row.
local function SetDetailLine(line, metric, detail)
  line.metric, line.charKey, line.canExpand, line.viewed, line.detail = metric, nil, false, nil, detail
  ShowBanner(line, false)
  line.stripe:Hide()
  line.toggle:Hide()
  line.band:SetColorTexture(0, 0, 0, 0.35)
  line.band:Show()
  PlaceLabel(line, CHILD_INDENT)
  line.label:SetText(detail.label)
  line.value:SetText(detail.value)
  SetStar(line, false)
  line.gameIcon:Hide()
end

-- A value's place in the per-character list: bigger first, no value last.
local function SortValue(metric, value)
  if value == nil then
    return -math.huge
  elseif metric.kind == "keyed" then
    return ns.CountKeys(value)
  end
  return value
end

-- Characters that share their name and realm with another: shown with their level too, so
-- they can be told apart. Returns { [key] = true }.
local function Namesakes()
  local byName, namesakes = {}, {}
  for key, char in pairs(CountlessDB.chars) do
    local id = (char.name or key) .. "-" .. (char.realm or "") .. "-" .. (char.ruleset or "")
    if byName[id] then
      namesakes[byName[id]], namesakes[key] = true, true
    end
    byName[id] = key
  end
  return namesakes
end

-- Orders character keys by name, then ruleset, then realm, then key.
local function ByName(a, b)
  local ca, cb = CountlessDB.chars[a], CountlessDB.chars[b]
  local na, nb = ca.name or a, cb.name or b
  if na ~= nb then
    return na < nb
  end
  local sa, sb = ca.ruleset or "", cb.ruleset or ""
  if sa ~= sb then
    return sa < sb
  end
  local ra, rb = ca.realm or "", cb.realm or ""
  if ra ~= rb then
    return ra < rb
  end
  return a < b
end

-- Every character's value for a metric, biggest first, then by name.
local function CharacterEntries(metric)
  local realm = ns.char and ns.char.realm
  local namesakes = Namesakes()
  local entries = {}
  for key, char in pairs(CountlessDB.chars) do
    local value, _, fromGame = ns.GetStat(key, metric.id)
    local name = CharacterName(key)
    local details = {}
    if char.realm and char.realm ~= realm then
      details[#details + 1] = char.realm
    end
    if namesakes[key] and char.level then
      details[#details + 1] = "level " .. char.level
    end
    if #details > 0 then
      name = name .. " " .. SOFT .. table.concat(details, ", ") .. "|r"
    end
    entries[#entries + 1] = {
      key = key,
      sortName = char.name or key,
      name = name,
      value = value,
      fromGame = fromGame,
      noValue = not ns.HasValue(key, metric, value),
      order = SortValue(metric, value),
    }
  end
  table.sort(entries, function(a, b)
    if a.order ~= b.order then
      return a.order > b.order
    end
    if a.sortName ~= b.sortName then
      return a.sortName < b.sortName
    end
    return a.key < b.key
  end)
  return entries
end

local function CountCharacters()
  local n = 0
  for _ in pairs(CountlessDB.chars) do
    n = n + 1
  end
  return n
end

local function Matches(text)
  return text ~= nil and text:lower():find(searchText, 1, true) ~= nil
end

-- While inspecting, only the stats the game has for other players.
local function Visible(metric)
  return not Inspecting() or ns.IsInspectable(metric)
end

local function HasVisible(category)
  for _, section in ipairs(category.sections) do
    for _, metric in ipairs(section.metrics) do
      if Visible(metric) then
        return true
      end
    end
  end
  return false
end

-- The sections to show: the selected category's, or while searching, every section with a
-- match in any category (all of a section's stats when its section or category name matches).
local function ShownSections()
  if searchText == "" then
    if not Inspecting() then
      return categories[selectedCategory].sections
    end
    local shown = {}
    for _, section in ipairs(categories[selectedCategory].sections) do
      local metrics = {}
      for _, metric in ipairs(section.metrics) do
        if Visible(metric) then
          metrics[#metrics + 1] = metric
        end
      end
      if #metrics > 0 then
        shown[#shown + 1] = { name = section.name, metrics = metrics }
      end
    end
    return shown
  end
  local shown = {}
  for _, category in ipairs(categories) do
    local categoryMatches = Matches(category.name)
    for _, section in ipairs(category.sections) do
      local sectionMatches = categoryMatches or Matches(section.name)
      local metrics = {}
      for _, metric in ipairs(section.metrics) do
        if Visible(metric) and (sectionMatches or Matches(metric.label)) then
          metrics[#metrics + 1] = metric
        end
      end
      if #metrics > 0 then
        shown[#shown + 1] = { name = category.name .. ": " .. section.name, metrics = metrics }
      end
    end
  end
  return shown
end

local function RefreshStats()
  local hideEmpty = CountlessDB.settings.hideEmpty
  local key = CharKey()
  -- With one character there's nothing to compare.
  local canExpand = CountCharacters() > 1 and key ~= ns.COMPARED_KEY
  local n = 0
  local sections = ShownSections()
  for _, section in ipairs(sections) do
    local shownInSection = 0
    for _, metric in ipairs(section.metrics) do
      local value, holder, fromGame = ns.GetStat(key, metric.id)
      local noValue = not ns.HasValue(key, metric, value)
      if not (hideEmpty and noValue) then
        if shownInSection == 0 then
          n = n + 1
          SetHeader(GetLine(n), section.name)
        end
        shownInSection = shownInSection + 1
        n = n + 1
        if metric.details then
          local canOpen = value ~= nil and value ~= 0
          SetStat(GetLine(n), metric, shownInSection % 2 == 1, canOpen, value, holder, fromGame, noValue)
          -- Built only for an open row: this runs every second while the window is open.
          if canOpen and expanded[metric.id] then
            for _, detail in ipairs(metric.details(ns.GetRolls(key), key)) do
              n = n + 1
              SetDetailLine(GetLine(n), metric, detail)
            end
          end
        else
          SetStat(GetLine(n), metric, shownInSection % 2 == 1, canExpand, value, holder, fromGame, noValue)
        end
        if canExpand and expanded[metric.id] and not metric.details then
          for _, entry in ipairs(CharacterEntries(metric)) do
            if not (hideEmpty and entry.noValue) then
              n = n + 1
              SetCharacterLine(GetLine(n), metric, entry)
            end
          end
        end
      end
    end
  end
  if n == 0 then
    n = 1
    local message = "No stats with a value yet"
    if searchText ~= "" then
      message = #sections > 0 and "No matching stats have a value yet" or "No stats match"
    end
    SetMessage(GetLine(1), message)
  end
  for i = n + 1, #lines do
    lines[i]:Hide()
    lines[i].metric, lines[i].charKey, lines[i].canExpand, lines[i].detail = nil, nil, false, nil
  end
  content:SetHeight(math.max(1, n * ROW_HEIGHT))
end

-- The width a font string needs for its text on one line, or nil if the client can't say.
local function TextWidth(fontString)
  if not fontString then
    return nil
  end
  for _, method in ipairs({ "GetUnboundedStringWidth", "GetStringWidth" }) do
    local width = fontString[method] and fontString[method](fontString)
    if type(width) == "number" and width > 0 then
      return width
    end
  end
  return nil
end

-- Sets the picker's text and fits the button to it (see PICKER_MAX_WIDTH).
local function SetPickerText(text)
  pickerButton:SetText(text)
  local fontString = pickerButton:GetFontString()
  local needed = TextWidth(fontString)
  if not needed then
    return
  end
  local width = math.min(PICKER_MAX_WIDTH, math.max(PICKER_MIN_WIDTH, needed + PICKER_PADDING))
  pickerButton:SetWidth(width)
  fontString:SetWidth(width - PICKER_PADDING + 10)
  fontString:SetWordWrap(false)
end

-- Greys a category button out (it does nothing when clicked), or puts it back.
local function SetUnavailable(button, unavailable)
  button.unavailable = unavailable
  button.background:SetAlpha(unavailable and 0.45 or 1)
  button.highlight:SetAlpha(unavailable and 0 or 1)
  if unavailable then
    button.text:SetTextColor(0.5, 0.5, 0.5)
  else
    button.text:SetTextColor(1, 0.82, 0) -- GameFontNormal's gold
  end
end

-- Whether the target is a player you could inspect (/cl inspect checks the rest).
local function CanInspectTarget()
  return UnitExists("target") and UnitIsPlayer("target") and not UnitIsUnit("target", "player") and true or false
end

-- Greys "Inspect target" without a player to inspect, and puts it next to the Remove button
-- when that one shows.
local function RefreshInspectButton()
  inspectButton:SetEnabled(CanInspectTarget())
  inspectButton:ClearAllPoints()
  if removeButton:IsShown() then
    inspectButton:SetPoint("RIGHT", removeButton, "LEFT", -4, 0)
  else
    inspectButton:SetPoint("TOPRIGHT", window, "TOPRIGHT", -INSET - 8, -35)
  end
end

local function RefreshHeader()
  local text
  if selectedChar == false then
    text = "All characters"
  else
    text = ns.LookupChar(selectedChar) and CharacterName(selectedChar, true) or "?"
    if selectedChar == ns.COMPARED_KEY then
      text = "Inspecting: " .. text
    end
  end
  SetPickerText(text)
  removeButton:SetShown(selectedChar ~= false and selectedChar ~= ns.charKey)
  if selectedChar == ns.COMPARED_KEY then
    removeButton:SetText("Stop inspecting")
  else
    removeButton:SetText(removeArmed and "Click again to remove" or "Remove character")
  end
  RefreshInspectButton()
  -- While searching, the results come from every category: none is lit.
  for i, button in ipairs(categoryButtons) do
    SetUnavailable(button, not HasVisible(categories[i]))
    button.selected:SetShown(searchText == "" and i == selectedCategory)
  end
  summaryButton.selected:SetShown(searchText == "" and selectedCategory == SUMMARY)
  comingButton.selected:SetShown(searchText == "" and selectedCategory == COMING)
  hideEmptyCheck:SetChecked(CountlessDB.settings.hideEmpty and true or false)
end

-- Redraws everything shown. Also adds the session time so far, so time stats are current.
function ns.RefreshWindow()
  if not (window and window:IsShown()) then
    return
  end
  if selectedChar and not ns.LookupChar(selectedChar) then
    selectedChar = ns.charKey or false
  end
  ns.FlushSession()
  if selectedCategory > SUMMARY and not HasVisible(categories[selectedCategory]) then
    selectedCategory = SUMMARY -- a category with nothing to show for an inspected player
  end
  RefreshHeader()
  -- Exactly one of the summary, the "Coming next" page and the stats is shown; a search always
  -- shows stats.
  local onSummary = searchText == "" and selectedCategory == SUMMARY
  local onComing = searchText == "" and selectedCategory == COMING
  summary.frame:SetShown(onSummary)
  coming.frame:SetShown(onComing)
  scrollFrame:SetShown(not onSummary and not onComing)
  if onSummary then
    RefreshSummary()
  elseif not onComing then
    RefreshStats()
  end
end

-- Summary page: big tiles ------------------------------------------------------------------

local TILE_COLUMNS, TILE_HEIGHT, TILE_GAP = 2, 58, 8
local COUNT_HEIGHT = 64
local TEASER_SHIFT = 32 -- how far the tiles and counts move down for the Hardcore teaser line

-- The first font object the client has, so a missing one falls back instead of erroring.
local function FontObject(...)
  for i = 1, select("#", ...) do
    local name = select(i, ...)
    if _G[name] then
      return name
    end
  end
end

-- A dark box with a thin gold edge, the parchment of the game's achievement buttons inside.
local function Box(parent)
  local box = CreateFrame("Button", nil, parent)
  local edge = box:CreateTexture(nil, "BACKGROUND", nil, -2)
  edge:SetAllPoints(box)
  edge:SetColorTexture(0.6, 0.45, 0.15, 0.9)
  local fill = box:CreateTexture(nil, "BACKGROUND", nil, -1)
  fill:SetPoint("TOPLEFT", box, "TOPLEFT", 1, -1)
  fill:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -1, 1)
  fill:SetColorTexture(0.08, 0.06, 0.04, 0.92)
  local parchment = box:CreateTexture(nil, "BACKGROUND")
  parchment:SetPoint("TOPLEFT", box, "TOPLEFT", 1, -1)
  parchment:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -1, 1)
  parchment:SetTexture(ART .. "Parchment-Horizontal")
  parchment:SetAlpha(0.25)
  local highlight = box:CreateTexture(nil, "HIGHLIGHT")
  highlight:SetAllPoints(box)
  highlight:SetColorTexture(1, 0.82, 0, 0.08)
  box.value = box:CreateFontString(nil, "OVERLAY", FontObject("GameFontHighlightHuge", "GameFontHighlightLarge",
    "GameFontNormalLarge"))
  box.label = box:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  return box
end

local function OnTileClick(tile, button)
  if not tile.metric then
    return
  end
  if button == "RightButton" then
    ns.ToggleSummary(tile.metric.id, Inspecting())
    GameTooltip:Hide()
    ns.RefreshWindow()
    return
  end
  -- Left-click: open the stat's category.
  for i, category in ipairs(categories) do
    if category.name == tile.metric.category then
      selectedCategory = i
      scrollFrame:SetVerticalScroll(0)
      ns.RefreshWindow()
      return
    end
  end
end

local function ShowTileTooltip(tile)
  if tile.metric then
    ShowStatTooltip(tile)
    return
  end
  if tile.info then
    GameTooltip:SetOwner(tile, "ANCHOR_RIGHT")
    GameTooltip:AddLine(tile.label:GetText(), 1, 1, 1)
    GameTooltip:AddLine(tile.info, 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
  end
end

local function CreateSummary()
  -- Money is long (three numbers and three coins), so its tiles use a smaller font.
  local valueFont = FontObject("GameFontHighlightHuge", "GameFontHighlightLarge", "GameFontNormalLarge")
  local moneyFont = FontObject("GameFontHighlightLarge", "GameFontNormalLarge")
  local frame = CreateFrame("Frame", nil, window)
  frame:SetAllPoints(scrollFrame)
  summary = { frame = frame, tiles = {}, counts = {} }
  local width = content:GetWidth() -- set explicitly, unlike the anchored scroll frame

  local tagline = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  tagline:SetPoint("TOP", frame, "TOP", 0, -6)
  tagline:SetText("How many times did I...?")
  summary.tagline = tagline
  summary.shift = 0

  -- The Hardcore teaser, under the tagline; the tiles move down while it shows.
  local teaser = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  teaser:SetPoint("TOP", tagline, "BOTTOM", 0, -4)
  teaser:SetWidth(width - 16)
  teaser:SetText("")
  teaser:Hide()
  summary.teaser = teaser

  local tileWidth = (width - TILE_GAP * (TILE_COLUMNS + 1)) / TILE_COLUMNS
  for i = 1, SUMMARY_MAX do
    local tile = Box(frame)
    local column, row = (i - 1) % TILE_COLUMNS, math.floor((i - 1) / TILE_COLUMNS)
    tile:SetSize(tileWidth, TILE_HEIGHT)
    tile.valueFont, tile.moneyFont = valueFont, moneyFont
    tile.x, tile.y = TILE_GAP + column * (tileWidth + TILE_GAP), -34 - row * (TILE_HEIGHT + TILE_GAP)
    tile:SetPoint("TOPLEFT", frame, "TOPLEFT", tile.x, tile.y)
    tile.value:SetPoint("TOP", tile, "TOP", 0, -8)
    tile.value:SetWidth(tileWidth - 2 * (GAME_ICON_WIDTH + 4)) -- clear of the game's logo in the corner
    tile.value:SetWordWrap(false)
    tile.label:SetPoint("BOTTOM", tile, "BOTTOM", 0, 8)
    tile.label:SetWidth(tileWidth - 34)
    tile.label:SetWordWrap(false)
    tile.gameIcon = tile:CreateTexture(nil, "OVERLAY")
    tile.gameIcon:SetTexture(GAME_ICON)
    tile.gameIcon:SetSize(GAME_ICON_WIDTH, GAME_ICON_HEIGHT)
    tile.gameIcon:SetPoint("TOPRIGHT", tile, "TOPRIGHT", -4, -4)
    tile:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    tile:SetScript("OnClick", OnTileClick)
    tile:SetScript("OnEnter", ShowTileTooltip)
    tile:SetScript("OnLeave", HideTooltip)
    summary.tiles[i] = tile
  end

  local rows = math.ceil(SUMMARY_MAX / TILE_COLUMNS)
  local countsTitle = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge") -- like the tagline
  countsTitle.y = -34 - rows * (TILE_HEIGHT + TILE_GAP) - 2
  countsTitle:SetPoint("TOP", frame, "TOP", 0, countsTitle.y)
  countsTitle:SetText("Countless in numbers")
  summary.countsTitle = countsTitle
  local countsTop = -34 - rows * (TILE_HEIGHT + TILE_GAP) - 22
  local countWidth = (width - TILE_GAP * 4) / 3
  local countInfo = {
    { "Unique stats counted", "Every stat Countless shows, its own and the game's." },
    { "Counted by Countless", "Stats Countless counts itself. Some also have a lifetime number from the game." },
    { "From World of Warcraft", "Stats with a number from the game itself (its statistics, /played, your level). "
      .. "Some are counted by Countless too, so the two add up to more than the total." },
  }
  for i, info in ipairs(countInfo) do
    local box = Box(frame)
    box:SetSize(countWidth, COUNT_HEIGHT)
    box.x, box.y = TILE_GAP + (i - 1) * (countWidth + TILE_GAP), countsTop
    box:SetPoint("TOPLEFT", frame, "TOPLEFT", box.x, box.y)
    box.value:SetPoint("TOP", box, "TOP", 0, -10)
    box.label:SetPoint("BOTTOM", box, "BOTTOM", 0, 8)
    box.label:SetWidth(countWidth - 8)
    box.label:SetText(info[1])
    box.info = info[2]
    box:SetScript("OnEnter", ShowTileTooltip)
    box:SetScript("OnLeave", HideTooltip)
    summary.counts[i] = box
  end
  frame:Hide()
end

-- Shows or hides the teaser line and moves the tiles and counts to make room for it.
local function SetSummaryTeaser(text)
  local shift = text and TEASER_SHIFT or 0
  summary.teaser:SetText(text or "")
  summary.teaser:SetShown(text ~= nil)
  if shift == summary.shift then
    return
  end
  summary.shift = shift
  for _, tile in ipairs(summary.tiles) do
    tile:SetPoint("TOPLEFT", summary.frame, "TOPLEFT", tile.x, tile.y - shift)
  end
  summary.countsTitle:SetPoint("TOP", summary.frame, "TOP", 0, summary.countsTitle.y - shift)
  for _, box in ipairs(summary.counts) do
    box:SetPoint("TOPLEFT", summary.frame, "TOPLEFT", box.x, box.y - shift)
  end
end

function RefreshSummary()
  local key = CharKey()
  local metrics = {}
  local inspect = Inspecting()
  -- The heading is about whoever is shown. The Hardcore teaser speaks to you: not while inspecting.
  local who = inspect and CharacterName(ns.COMPARED_KEY, true) or "I"
  summary.tagline:SetText("How many times did " .. who .. "...?")
  SetSummaryTeaser(not inspect and ns.HardcoreTeaser(ns.ServerNow(), ns.HasHardcoreCharacter()) or nil)
  for _, id in ipairs(ns.SummaryIDs(inspect)) do
    local metric = ns.METRIC_BY_ID[id]
    if metric and (not inspect or ns.IsInspectable(metric)) and #metrics < SUMMARY_MAX then
      metrics[#metrics + 1] = metric
    end
  end
  for i, tile in ipairs(summary.tiles) do
    local metric = metrics[i]
    tile.metric, tile.holder = metric, nil
    local font = metric and metric.format == "money" and tile.moneyFont or tile.valueFont
    if font then
      tile.value:SetFontObject(font)
    end
    if metric then
      local value, holder, fromGame = ns.GetStat(key, metric.id)
      tile.holder = holder -- whose record it is: named in the tooltip, there's no room on the tile
      tile.value:SetText(ns.FormatStat(metric, value, nil, not ns.HasValue(key, metric, value)))
      tile.label:SetText(metric.label)
      tile.gameIcon:SetShown(fromGame == true)
      tile:SetAlpha(1)
    else
      tile.value:SetText(SOFT .. "+|r")
      tile.label:SetText(SOFT .. (i == #metrics + 1 and "Right-click any stat to add it" or "") .. "|r")
      tile.gameIcon:Hide()
      tile:SetAlpha(0.85)
    end
  end
  -- The counts are about Countless, not the inspected player.
  summary.countsTitle:SetShown(not inspect)
  for _, box in ipairs(summary.counts) do
    box:SetShown(not inspect)
  end
  local total, own, fromGame = ns.MetricCounts()
  summary.counts[1].value:SetText(ns.FormatNumber(total))
  summary.counts[2].value:SetText(ns.FormatNumber(own))
  summary.counts[3].value:SetText(ns.FormatNumber(fromGame))
end

-- "Coming next" page ------------------------------------------------------------------------

local ADDRESS_HEIGHT = 22

-- A box showing an address to copy: click it, then Ctrl+C. Typing can't change it.
local function CreateAddressBox(parent, url, width)
  local box = CreateFrame("EditBox", nil, parent, ns.Template("InputBoxTemplate"))
  box:SetSize(width, ADDRESS_HEIGHT)
  box:SetAutoFocus(false)
  box:SetFontObject("GameFontHighlightSmall")
  if not ns.Template("InputBoxTemplate") then
    box:SetTextInsets(6, 6, 0, 0)
    local background = box:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints(box)
    background:SetColorTexture(0, 0, 0, 0.5)
  end
  box.url = url
  box:SetText(url)
  box:SetCursorPosition(0)
  box:SetScript("OnTextChanged", function(self, userInput)
    if userInput then -- typed or pasted: put the address back
      self:SetText(self.url)
      self:HighlightText()
    end
  end)
  local function SelectAll(self)
    self:HighlightText()
  end
  box:SetScript("OnEditFocusGained", SelectAll)
  box:SetScript("OnMouseUp", SelectAll) -- a click in a box that already has focus only moves the cursor
  local function Leave(self)
    self:ClearFocus()
  end
  box:SetScript("OnEscapePressed", Leave)
  box:SetScript("OnEnterPressed", Leave)
  return box
end

-- Releases the keyboard if one of the address boxes holds it.
local function ClearComingFocus()
  if coming then
    for _, box in ipairs(coming.boxes) do
      box:ClearFocus()
    end
  end
end

-- Same place and style as the summary. Texts stack under each other, so none overlaps.
local function CreateComing()
  local frame = CreateFrame("Frame", nil, window)
  frame:SetAllPoints(scrollFrame)
  coming = { frame = frame, boxes = {}, texts = {} }
  local width = content:GetWidth()
  local last
  local lastX = 0 -- the last one's indent: each is placed relative to it

  -- x: the indent from the page's left margin.
  local function AddText(fontObject, text, gap, x)
    x = x or 0
    local fs = frame:CreateFontString(nil, "OVERLAY", fontObject)
    if last then
      fs:SetPoint("TOPLEFT", last, "BOTTOMLEFT", x - lastX, -gap)
    else
      fs:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -8)
    end
    fs:SetWidth(width - 24 - x)
    fs:SetJustifyH("LEFT")
    fs:SetText(text)
    coming.texts[#coming.texts + 1] = fs
    last, lastX = fs, x
    return fs
  end

  AddText("GameFontNormalLarge", "Coming next", 0)
  for _, group in ipairs(ns.COMING) do
    AddText("GameFontNormal", group.title, 14)
    for _, item in ipairs(group.items) do
      AddText("GameFontHighlight", "- " .. item, 4, 8)
    end
  end
  AddText("GameFontNormal", "Missing a stat? Found a bug? Tell us.", 18)
  for _, entry in ipairs(ns.FeedbackLinks()) do
    local label = AddText("GameFontHighlightSmall", entry.label .. " (click, then Ctrl+C to copy)", 10)
    local box = CreateAddressBox(frame, entry.url, width - 24)
    box:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -4)
    coming.boxes[#coming.boxes + 1] = box
    last = box
  end
  frame:SetScript("OnHide", ClearComingFocus)
  frame:Hide()
end

-- Character menu ---------------------------------------------------------------------------

local function Select(charKey)
  selectedChar = charKey
  removeArmed = false
  menu:Hide()
  ns.RefreshWindow()
end

-- Rulesets in the order of the game's ruleset choice screen; others after them, unknown last.
local RULESET_ORDER = { Normal = 1, PvP = 2, Roleplay = 3, ["Roleplay PvP"] = 4 }
local UNKNOWN_RULESET = "Unknown ruleset" -- saved before rulesets were, not logged in since

local function RulesetOrder(ruleset)
  if ruleset == nil then
    return math.huge, ""
  end
  return RULESET_ORDER[ruleset] or 100, ruleset
end

-- The menu: characters grouped under a header per ruleset, this character first in its group,
-- then the others by name; "All characters" last. Each entry is a character key, false for
-- all characters, or { header = text }.
local function MenuEntries()
  local groups, names = {}, {}
  for key, char in pairs(CountlessDB.chars) do
    local ruleset = char.ruleset or UNKNOWN_RULESET
    if not groups[ruleset] then
      groups[ruleset] = {}
      names[#names + 1] = ruleset
    end
    table.insert(groups[ruleset], key)
  end
  table.sort(names, function(a, b)
    local oa, na = RulesetOrder(a ~= UNKNOWN_RULESET and a or nil)
    local ob, nb = RulesetOrder(b ~= UNKNOWN_RULESET and b or nil)
    if oa ~= ob then
      return oa < ob
    end
    return na < nb
  end)
  local entries = {}
  for _, ruleset in ipairs(names) do
    entries[#entries + 1] = { header = ruleset }
    local keys = groups[ruleset]
    table.sort(keys, function(a, b)
      if (a == ns.charKey) ~= (b == ns.charKey) then
        return a == ns.charKey
      end
      return ByName(a, b)
    end)
    for _, key in ipairs(keys) do
      entries[#entries + 1] = key
    end
  end
  if ns.compared then
    entries[#entries + 1] = { header = "Inspected (this session)" }
    entries[#entries + 1] = ns.COMPARED_KEY
  end
  entries[#entries + 1] = false
  return entries
end

local function MenuButton(i)
  local button = menuButtons[i]
  if not button then
    button = CreateFrame("Button", nil, menu)
    button:SetHeight(MENU_ROW_HEIGHT)
    button:SetPoint("TOPLEFT", menu, "TOPLEFT", 6, -6 - (i - 1) * MENU_ROW_HEIGHT)
    button:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -6 - MENU_ARROW_SIZE, -6 - (i - 1) * MENU_ROW_HEIGHT)
    button.text = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    button.highlight = button:CreateTexture(nil, "HIGHLIGHT")
    button.highlight:SetAllPoints(button)
    button.highlight:SetColorTexture(1, 1, 1, 0.1)
    button:SetScript("OnClick", function(self)
      if self.key ~= nil then -- headers aren't clickable
        Select(self.key)
      end
    end)
    menuButtons[i] = button
  end
  return button
end

-- Shows one menu entry on a button. Returns the text's indent.
local function SetMenuEntry(button, entry)
  local indent = 4
  if type(entry) == "table" then
    button.key, button.header = nil, entry.header
    button.text:SetText(GOLD .. entry.header .. "|r")
  else
    button.key, button.header = entry, nil
    if entry == false then
      button.text:SetText("All characters")
    else
      indent = MENU_INDENT
      local char = ns.LookupChar(entry)
      local details = (char.realm or "") .. (char.level and ", level " .. char.level or "")
      if entry == ns.charKey then
        details = details .. ", this character"
      elseif entry == ns.COMPARED_KEY then
        details = "game statistics only"
      end
      -- The header above already names the ruleset.
      button.text:SetText(CharacterName(entry, true) .. " " .. GREY .. details .. "|r")
    end
  end
  button.highlight:SetShown(button.header == nil)
  button.text:ClearAllPoints()
  button.text:SetPoint("LEFT", button, "LEFT", indent, 0)
  return indent
end

-- Shows the menu's entries from menuOffset on, at most MENU_MAX_ROWS of them.
local function RenderMenu()
  local rows = math.min(#menuEntries, MENU_MAX_ROWS)
  menuOffset = math.max(0, math.min(menuOffset, #menuEntries - rows))
  for i = 1, rows do
    local button = MenuButton(i)
    SetMenuEntry(button, menuEntries[menuOffset + i])
    button:Show()
  end
  for i = rows + 1, #menuButtons do
    menuButtons[i]:Hide()
  end
  menu.up:SetShown(menuOffset > 0)
  menu.down:SetShown(menuOffset + rows < #menuEntries)
  menu:SetHeight(12 + rows * MENU_ROW_HEIGHT)
end

local function ScrollMenu(rows)
  menuOffset = menuOffset + rows
  RenderMenu()
end

local function ShowMenu()
  menuEntries = MenuEntries()
  -- As wide as the widest entry, scrolled or not.
  local widest = 0
  local measure = MenuButton(1)
  for i, entry in ipairs(menuEntries) do
    local indent = SetMenuEntry(measure, entry)
    widest = math.max(widest, (TextWidth(measure.text) or 0) + indent)
    if entry == selectedChar then
      -- Open scrolled so the character being viewed is in sight.
      menuOffset = math.max(0, i - MENU_MAX_ROWS)
    end
  end
  menu:SetWidth(math.max(MENU_MIN_WIDTH, widest + 20 + MENU_ARROW_SIZE))
  RenderMenu()
  menu:Show()
end

-- The menu's scroll arrows, at its top and bottom right; shown only when there's more that way.
local function CreateMenuArrow(direction)
  local arrow = CreateFrame("Button", nil, menu)
  arrow:SetSize(MENU_ARROW_SIZE, MENU_ARROW_SIZE)
  local name = direction < 0 and "Up" or "Down"
  arrow:SetNormalTexture("Interface\\Buttons\\UI-ScrollBar-Scroll" .. name .. "Button-Up")
  arrow:SetPushedTexture("Interface\\Buttons\\UI-ScrollBar-Scroll" .. name .. "Button-Down")
  arrow:SetHighlightTexture("Interface\\Buttons\\UI-ScrollBar-Scroll" .. name .. "Button-Highlight", "ADD")
  if direction < 0 then
    arrow:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -5, -6)
  else
    arrow:SetPoint("BOTTOMRIGHT", menu, "BOTTOMRIGHT", -5, 6)
  end
  arrow:SetScript("OnClick", function()
    ScrollMenu(direction * 3)
  end)
  arrow:Hide()
  return arrow
end

-- Forgets the inspected player, and an answer still on its way, and goes back to your own stats.
local function EndInspect()
  ns.CancelInspect()
  ns.ClearCompared()
  if selectedChar == ns.COMPARED_KEY then
    selectedChar = ns.charKey or false
  end
end

local function OnRemoveClick()
  if selectedChar == ns.COMPARED_KEY then
    EndInspect()
    Select(ns.charKey or false)
    return
  end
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
  local char = CountlessDB.chars[key]
  local label = tostring(key)
  if char and char.name then
    label = char.name .. (char.realm and "-" .. char.realm or "")
    if char.ruleset then
      label = label .. " (" .. char.ruleset .. ")"
    end
  end
  if ns.RemoveCharacter(key) then
    ns.Print("Removed " .. label .. ".")
  end
  Select(ns.charKey or false)
end

-- Building the window -----------------------------------------------------------------------

local function SavePosition()
  local point, _, relativePoint, x, y = window:GetPoint()
  local saved = CountlessDB.settings.window
  saved.point, saved.relativePoint, saved.x, saved.y = point, relativePoint, x, y
end

-- A texture of the game's Achievements art. coords: { left, right, top, bottom } or nil.
local function Art(parent, layer, file, coords)
  local tex = parent:CreateTexture(nil, layer)
  tex:SetTexture(ART .. file)
  if coords then
    tex:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
  end
  return tex
end

-- The Achievements window's frame: wood border, rock background, metal inner border with
-- joints, and carved wood corners (positions and coordinates as in Blizzard_AchievementUI.xml).
local function DecorateWindow()
  if window.SetBackdrop then
    window:SetBackdrop({ edgeFile = ART .. "WoodBorder", edgeSize = 64, tileEdge = true })
  end
  local background = window:CreateTexture(nil, "BACKGROUND", nil, -1)
  background:SetPoint("TOPLEFT", window, "TOPLEFT", 16, -16)
  background:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -16, 16)
  if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(BACKGROUND_ATLAS) then
    background:SetAtlas(BACKGROUND_ATLAS)
  else
    background:SetColorTexture(0.12, 0.09, 0.06, 1)
  end

  local left = Art(window, "ARTWORK", "MetalBorder-Left", { 0, 1, 0, 0.87 })
  left:SetWidth(16)
  left:SetPoint("TOPLEFT", window, "TOPLEFT", 14, -28)
  left:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", 14, 28)
  local right = Art(window, "ARTWORK", "MetalBorder-Left", { 1, 0, 0.87, 0 })
  right:SetWidth(16)
  right:SetPoint("TOPRIGHT", window, "TOPRIGHT", -13, -28)
  right:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -13, 28)
  local top = Art(window, "ARTWORK", "MetalBorder-Top", { 0.87, 0, 0, 1 })
  top:SetHeight(16)
  top:SetPoint("TOPLEFT", window, "TOPLEFT", 28, -12)
  top:SetPoint("TOPRIGHT", window, "TOPRIGHT", -28, -12)
  local bottom = Art(window, "ARTWORK", "MetalBorder-Top", { 0, 0.87, 1, 0 })
  bottom:SetHeight(16)
  bottom:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", 28, 13)
  bottom:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -28, 13)

  local corners = {
    -- point, joint x, y, joint coords, wood x, y, wood coords
    { "TOPLEFT", 9, -7, { 1, 0, 1, 0 }, 4, -2, { 0, 1, 0, 1 } },
    { "TOPRIGHT", -8, -7, { 0, 1, 1, 0 }, -4, -2, { 1, 0, 0, 1 } },
    { "BOTTOMLEFT", 9, 8, { 1, 0, 0, 1 }, 4, 3, { 0, 1, 1, 0 } },
    { "BOTTOMRIGHT", -8, 8, { 0, 1, 0, 1 }, -4, 3, { 1, 0, 1, 0 } },
  }
  for _, c in ipairs(corners) do
    local joint = Art(window, "OVERLAY", "MetalBorder-Joint", c[4])
    joint:SetSize(32, 32)
    joint:SetPoint(c[1], window, c[1], c[2], c[3])
    local wood = Art(window, "OVERLAY", "WoodBorder-Corner", c[7])
    wood:SetSize(64, 64)
    wood:SetPoint(c[1], window, c[1], c[5], c[6])
  end

  -- Left: parchment behind the categories, with the Achievements watermark.
  local parchment = Art(window, "ARTWORK", "Parchment", { 0, 0.5, 0, 1 })
  parchment:SetWidth(LEFT_WIDTH)
  parchment:SetPoint("TOPLEFT", window, "TOPLEFT", INSET, -TOP)
  parchment:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", INSET, INSET)
  local watermark = Art(window, "ARTWORK", "AchievementWatermark")
  watermark:SetDrawLayer("ARTWORK", 1)
  watermark:SetSize(LEFT_WIDTH, LEFT_WIDTH)
  watermark:SetPoint("BOTTOMLEFT", parchment, "BOTTOMLEFT")

  -- Right: the Statistics background behind the rows.
  local stats = Art(window, "ARTWORK", "StatsBackground")
  stats:SetPoint("TOPLEFT", window, "TOPLEFT", INSET + LEFT_WIDTH + 6, -TOP)
  stats:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -INSET, INSET)
end

-- A category, as the game's bronze-framed category button.
-- i: the category's index (SUMMARY or COMING for those pages); slot: its place in the list.
local function CreateCategoryButton(i, name, parent, slot)
  local button = CreateFrame("Button", nil, parent)
  button:SetSize(LEFT_WIDTH - 16, ROW_HEIGHT)
  button:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -(slot - 1) * CATEGORY_STEP)
  local background = Art(button, "BACKGROUND", "Category-Background", { 0, 0.6640625, 0, 1 })
  button.background = background
  background:SetHeight(32)
  background:SetPoint("TOPLEFT", button, "TOPLEFT")
  background:SetPoint("TOPRIGHT", button, "TOPRIGHT")
  -- Lit while selected, and while hovered (the game's highlight texture).
  button.selected = Art(button, "ARTWORK", "Category-Highlight", { 0, 0.6640625, 0, 1 })
  button.selected:SetBlendMode("ADD")
  button.selected:SetPoint("TOPLEFT", button, "TOPLEFT")
  button.selected:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, -7)
  local highlight = Art(button, "HIGHLIGHT", "Category-Highlight", { 0, 0.6640625, 0, 1 })
  highlight:SetBlendMode("ADD")
  button.highlight = highlight
  highlight:SetPoint("TOPLEFT", button, "TOPLEFT")
  highlight:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, -7)
  local text = button:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  text:SetPoint("LEFT", button, "LEFT", 14, 1)
  text:SetJustifyH("LEFT")
  text:SetText(name)
  button.text = text
  button:SetScript("OnClick", function(self)
    if self.unavailable then
      return
    end
    selectedCategory = i
    ns.ClearSearch()
    scrollFrame:SetVerticalScroll(0) -- start the category at its top
    ns.RefreshWindow()
  end)
  return button
end

-- How far the category list scrolls with this many categories (0: they all fit).
function ns.CategoryScrollRange(count)
  local shown = HEIGHT - CATEGORY_TOP - CATEGORY_BOTTOM
  local needed = count * CATEGORY_STEP - (CATEGORY_STEP - ROW_HEIGHT) + CATEGORY_ART_BELOW
  return math.max(0, needed - shown)
end

-- The category buttons, in a frame that clips them above the checkbox and scrolls with the
-- mouse wheel when they don't all fit.
local function CreateCategoryList()
  categoryList = CreateFrame("ScrollFrame", nil, window)
  categoryList:SetPoint("TOPLEFT", window, "TOPLEFT", INSET + 8, -CATEGORY_TOP)
  categoryList:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", INSET + 8, CATEGORY_BOTTOM)
  categoryList:SetWidth(LEFT_WIDTH - 16)
  local child = CreateFrame("Frame", nil, categoryList)
  local slots = #categories + 3 -- the summary first, then Hardcore and Coming next last
  child:SetSize(LEFT_WIDTH - 16, slots * CATEGORY_STEP + CATEGORY_ART_BELOW)
  categoryList:SetScrollChild(child)
  summaryButton = CreateCategoryButton(SUMMARY, "Dashboard", child, 1)
  for i, category in ipairs(categories) do
    local button = CreateCategoryButton(i, category.name, child, i + 1)
    button:SetScript("OnEnter", function(self)
      if self.unavailable then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(category.name, 1, 1, 1)
        GameTooltip:AddLine("The game has no statistics here for other players.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
      end
    end)
    button:SetScript("OnLeave", HideTooltip)
    categoryButtons[i] = button
  end
  -- Hardcore: not a category yet. Grey, doing nothing when clicked; the mouse stays on for its tooltip.
  hardcoreButton = CreateCategoryButton(nil, "Hardcore", child, #categories + 2)
  hardcoreButton:SetScript("OnClick", function() end)
  hardcoreButton.background:SetAlpha(0.45)
  hardcoreButton.highlight:SetAlpha(0)
  hardcoreButton.selected:Hide() -- RefreshHeader never touches this one: it stays unlit
  hardcoreButton.text:SetTextColor(0.5, 0.5, 0.5)
  hardcoreButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    for n, line in ipairs(ns.HardcoreTooltipLines(ns.ServerNow())) do
      if n == 1 then
        GameTooltip:AddLine(line, 1, 1, 1)
      else
        GameTooltip:AddLine(line, 0.8, 0.8, 0.8, true)
      end
    end
    GameTooltip:Show()
  end)
  hardcoreButton:SetScript("OnLeave", HideTooltip)
  comingButton = CreateCategoryButton(COMING, "Coming next", child, #categories + 3)
  local range = ns.CategoryScrollRange(slots)
  categoryList.range = range
  if range > 0 then
    categoryList:EnableMouseWheel(true)
    categoryList:SetScript("OnMouseWheel", function(self, delta)
      local new = self:GetVerticalScroll() - delta * CATEGORY_STEP
      self:SetVerticalScroll(math.max(0, math.min(new, range)))
    end)
  end
end

-- Search ----------------------------------------------------------------------------------

local function OnSearchTextChanged(box)
  local text = (box:GetText() or ""):lower():match("^%s*(.-)%s*$")
  if text ~= searchText then
    searchText = text
    scrollFrame:SetVerticalScroll(0)
    ns.RefreshWindow()
  end
end

-- Ends a search (clicking a category does this too).
function ns.ClearSearch()
  if searchBox then
    searchBox:SetText("")
    searchBox:ClearFocus()
  end
  searchText = ""
end

-- The search box above the categories: the game's search box (magnifier, "Search" hint,
-- clear button) if the client has the template, otherwise a plain box with its own hint.
-- Enter and Escape leave the box; the text stays until cleared.
local function CreateSearchBox()
  local template = ns.Template("SearchBoxTemplate")
  -- Named: older versions of the template find their parts by the box's name.
  searchBox = CreateFrame("EditBox", "CountlessWindowSearchBox", window, template)
  searchBox:SetSize(LEFT_WIDTH - 30, 20)
  searchBox:SetPoint("TOPLEFT", window, "TOPLEFT", INSET + 16, -TOP - 8)
  searchBox:SetAutoFocus(false)
  searchBox:SetMaxLetters(SEARCH_MAX_LETTERS)
  local function Leave(self)
    self:ClearFocus()
  end
  if template then
    -- Keep the template's own handlers (clear button, hint): add to them.
    searchBox:HookScript("OnTextChanged", OnSearchTextChanged)
    searchBox:HookScript("OnEnterPressed", Leave)
    return
  end
  searchBox:SetFontObject("GameFontHighlightSmall")
  searchBox:SetTextInsets(6, 6, 0, 0)
  local background = searchBox:CreateTexture(nil, "BACKGROUND")
  background:SetAllPoints(searchBox)
  background:SetColorTexture(0, 0, 0, 0.5)
  local hint = searchBox:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  hint:SetPoint("LEFT", searchBox, "LEFT", 6, 0)
  hint:SetText(GREY .. "Search|r")
  searchBox.hint = hint
  local function UpdateHint(self)
    hint:SetShown((self:GetText() or "") == "" and not self:HasFocus())
  end
  searchBox:SetScript("OnTextChanged", function(self)
    UpdateHint(self)
    OnSearchTextChanged(self)
  end)
  searchBox:SetScript("OnEditFocusGained", UpdateHint)
  searchBox:SetScript("OnEditFocusLost", UpdateHint)
  searchBox:SetScript("OnEnterPressed", Leave)
  searchBox:SetScript("OnEscapePressed", Leave)
end

local function CreateScrollArea()
  local template = ns.Template("UIPanelScrollFrameTemplate")
  local left = INSET + LEFT_WIDTH + 10
  -- The template's scrollbar sits outside the frame on the right: leave room for it.
  local right = template and INSET + 24 or INSET + 4
  scrollFrame = CreateFrame("ScrollFrame", "CountlessWindowScrollFrame", window, template)
  scrollFrame:SetPoint("TOPLEFT", window, "TOPLEFT", left, -TOP - 4)
  scrollFrame:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -right, INSET + 4)
  content = CreateFrame("Frame", nil, scrollFrame)
  content:SetSize(WIDTH - left - right, 1)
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
  selectedCategory = SUMMARY
  if selectedChar == nil then
    selectedChar = ns.charKey or false
  end

  window = CreateFrame("Frame", "CountlessWindow", UIParent, ns.Template("BackdropTemplate"))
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
  DecorateWindow()

  -- Title on a banner, centred at the top (the game's "recent" header art).
  local banner = Art(window, "ARTWORK", "RecentHeader", { 0, 1, 0, 0.71875 })
  banner:SetDrawLayer("ARTWORK", 2)
  banner:SetSize(220, 24)
  banner:SetPoint("TOP", window, "TOP", 0, -34)
  local title = window:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("CENTER", banner, "CENTER", 0, 0)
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

  pickerButton = ns.CreateButton(window, 200, "", function()
    if menu:IsShown() then
      menu:Hide()
    else
      ShowMenu()
    end
  end)
  pickerButton:SetPoint("TOPLEFT", window, "TOPLEFT", INSET + 8, -35)

  removeButton = ns.CreateButton(window, 150, "Remove character", OnRemoveClick)
  removeButton:SetPoint("TOPRIGHT", window, "TOPRIGHT", -INSET - 8, -35)
  inspectButton = ns.CreateButton(window, 120, "Inspect target", function()
    menu:Hide()
    ns.CompareWith("target")
  end)
  window:RegisterEvent("PLAYER_TARGET_CHANGED")
  window:SetScript("OnEvent", function()
    if window:IsShown() then
      RefreshInspectButton()
    end
  end)

  menu = ns.CreateBackdropFrame(nil, window)
  menu:SetWidth(MENU_MIN_WIDTH)
  menu:SetPoint("TOPLEFT", pickerButton, "BOTTOMLEFT", 0, -2)
  menu:SetFrameStrata("FULLSCREEN_DIALOG")
  menu:EnableMouse(true)
  menu:EnableMouseWheel(true)
  menu:SetScript("OnMouseWheel", function(_, delta)
    ScrollMenu(-delta)
  end)
  menu.up = CreateMenuArrow(-1)
  menu.down = CreateMenuArrow(1)
  menu:Hide()

  CreateSearchBox()
  hideEmptyCheck = ns.CreateCheck(window, "Hide stats with no value", function(checked)
    CountlessDB.settings.hideEmpty = checked
    ns.RefreshWindow()
  end)
  hideEmptyCheck:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", INSET + 14, CHECK_BOTTOM)
  CreateScrollArea() -- before the category list: its buttons scroll the stats to the top
  CreateSummary()
  CreateComing()
  CreateCategoryList()

  window:Hide() -- before the scripts below: creating the window is not closing it
  menu:Hide()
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
    ClearComingFocus() -- or the keyboard stays captured
    -- Closing the window ends inspecting. Hidden with the whole interface (Alt+Z), it stays open.
    if not window:IsShown() then
      EndInspect()
    end
  end)
end

-- Opens the window on the inspected player (called when their statistics arrive).
function ns.ShowCompared()
  if not window then
    CreateWindow()
  end
  window:Show()
  selectedCategory = SUMMARY
  Select(ns.COMPARED_KEY)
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
    inspectButton = inspectButton,
    categoryButtons = categoryButtons,
    summaryButton = summaryButton,
    hardcoreButton = hardcoreButton,
    comingButton = comingButton,
    summary = summary,
    coming = coming,
    categoryList = categoryList,
    scrollFrame = scrollFrame,
    searchBox = searchBox,
    hideEmptyCheck = hideEmptyCheck,
  }
end
