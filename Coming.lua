-- What's coming, and where to send feedback: data and pure logic for the Hardcore teaser and the
-- "Coming next" page. No frames here (see Window.lua).
local _, ns = ...

-- Hardcore goes live on Forever on 2027-02-04 at 23:00 UTC.
ns.HARDCORE_LAUNCH = 1801782000

local DAY = 86400
local TEASER_AFTER_LAUNCH = 7 * DAY -- "Hardcore is here" shows this long after launch
local TEASER_TAIL = " Countless will be counting your close calls."

-- True if any saved character plays on the Hardcore ruleset.
function ns.HasHardcoreCharacter()
  for _, char in pairs(CountlessDB and CountlessDB.chars or {}) do
    if char.ruleset == "Hardcore" then
      return true
    end
  end
  return false
end

-- The teaser line for the summary page, or nil when there's nothing to say.
-- now: server time (seconds); hasHardcore: whether a Hardcore character exists.
function ns.HardcoreTeaser(now, hasHardcore)
  local left = ns.HARDCORE_LAUNCH - now
  if left > DAY then
    -- Counted in dates (UTC), so on December 22 it's 44 days to February 4 at any hour.
    local days = math.floor(ns.HARDCORE_LAUNCH / DAY) - math.floor(now / DAY)
    return "Hardcore arrives " .. (days > 1 and "in " .. days .. " days." or "tomorrow.") .. TEASER_TAIL
  elseif left > 0 then
    return "Hardcore arrives within a day." .. TEASER_TAIL
  elseif left > -TEASER_AFTER_LAUNCH and not hasHardcore then
    return "Hardcore is here."
  end
  return nil
end

-- Plain words, no dates, no promises. Drop what a release builds (docs/release-workflow.md).
ns.COMING = {
  {
    title = "Planned",
    items = {
      "Your most flown routes and most visited flight masters",
      "Boat, zeppelin and tram trips",
      "What killed you",
      "The levels of the players you've killed",
      "A calendar of when you play",
      "Your own stats, made from two others",
      "Stats per hour played, to compare characters fairly",
      "Comparing Countless stats with other Countless players",
      "A guild page: leaderboard and comparing with guild members",
      "Drag Dashboard tiles to reorder them",
      "T-bags",
    },
  },
  {
    title = "With Hardcore",
    items = {
      "Fights against elites",
      "Deaths from falling and drowning",
      "Emergency buttons pressed",
      "Hall of the fallen",
    },
  },
}

-- Places to send feedback. An entry without a url isn't shown.
ns.FEEDBACK = {
  { label = "GitHub (bugs and stat requests)", url = "https://github.com/ProgTon/Countless/issues" },
  { label = "CurseForge (comments)", url = "https://www.curseforge.com/wow/addons/countless" },
}

-- The feedback entries that have an address, in order.
function ns.FeedbackLinks()
  local links = {}
  for _, entry in ipairs(ns.FEEDBACK) do
    if entry.url then
      links[#links + 1] = entry
    end
  end
  return links
end

-- The Hardcore category button's tooltip lines, in order.
function ns.HardcoreTooltipLines(now)
  local lines = { "Hardcore" }
  if now < ns.HARDCORE_LAUNCH then
    lines[#lines + 1] = "Coming with Hardcore on February 4"
  else
    lines[#lines + 1] = "Coming in a later version of Countless"
  end
  for _, group in ipairs(ns.COMING) do
    if group.title == "With Hardcore" then
      for _, item in ipairs(group.items) do
        lines[#lines + 1] = "- " .. item
      end
    end
  end
  lines[#lines + 1] = "See Coming next for more"
  return lines
end

-- The current server time, in seconds.
function ns.ServerNow()
  return GetServerTime and GetServerTime() or time()
end
