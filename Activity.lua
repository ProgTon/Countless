-- Counting what the player does: emotes, places visited. The caps keep SavedVariables bounded.
-- Logic apart from the events and hooks, which Tracker.lua owns.
local _, ns = ...

ns.ACTIVITY = {
  MAX_EMOTES = 300, -- different emotes kept; a new one over this isn't saved
  MAX_PLACES = 1500, -- different places kept; a new one over this isn't saved
}

-- Adds one to a keyed stat, unless the key is new and the table is already at `max` keys.
function ns.AddCapped(id, key, max)
  local char = ns.char
  if not char then
    return
  end
  local t = char.stats[id]
  if t and t[key] == nil then
    local count = 0
    for _ in pairs(t) do
      count = count + 1
    end
    if count >= max then
      return
    end
  end
  ns.AddKeyed(id, key)
end

-- An emote the player used: its token ("DANCE", saved in upper case). `suppressMoveError` is true for the game's own
-- emotes (the map's reading animation, `READ`): those aren't the player's.
function ns.CountEmote(token, suppressMoveError)
  if not (ns.IsReadable(token) and type(token) == "string" and token ~= "") then
    return
  end
  token = token:upper() -- a macro or another addon may pass "dance"
  if token == "READ" and suppressMoveError == true then
    return
  end
  ns.Add("emotesUsed")
  ns.AddCapped("emotes", token, ns.ACTIVITY.MAX_EMOTES)
end

-- A place the player is in ("Subzone, Zone"). `first` is true for the first place after a login
-- or /reload: it counts only if the place was never counted, so a reload isn't a new visit.
function ns.CountPlace(place, first)
  if not ns.char then
    return
  end
  if first then
    local places = ns.char.stats.subzones
    if places and places[place] then
      return
    end
  end
  ns.AddCapped("subzones", place, ns.ACTIVITY.MAX_PLACES)
end

-- How an emote token is shown: "/dance".
function ns.EmoteName(token)
  return "/" .. string.lower(token)
end
