-- Turning the client's own format strings (the game's global strings, in every language) into
-- Lua patterns, to read chat messages such as rolls, loot and reputation. No events here.
local _, ns = ...

-- The pattern for a format string: "%s rolls %d (%d-%d)" -> captures per %s / %d. Positional
-- forms ("%1$s", "%2$d") are supported. nArgs is how many arguments the string must have
-- (nil: any number up to 4). openEnd: don't require the end of the message (the game sometimes
-- adds a bonus to the end of a line): the pattern then stops after the last argument. Only when
-- that argument is a number: a name that comes last (some languages) would swallow the rest, so
-- the whole string is kept then.
-- Returns the pattern and `order`: order[i] is the argument number of capture i. nil for a format
-- that is missing, empty or doesn't have nArgs arguments.
function ns.MessagePattern(format, nArgs, openEnd)
  if type(format) ~= "string" or format == "" then
    return nil
  end
  local order, nextArg, lastKind = {}, 1, nil
  local pattern = format:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
  -- Escaped specifiers now read "%%s", "%%d" or "%%1%$s".
  pattern = pattern:gsub("%%%%(%d?)%%?%$?([sd])", function(index, kind)
    local arg = tonumber(index) or nextArg
    nextArg = nextArg + 1
    order[#order + 1] = arg
    lastKind = kind
    return kind == "s" and "(.+)" or "(%d+)"
  end)
  if #order == 0 or #order > 4 or (nArgs and #order ~= nArgs) then
    return nil
  end
  if openEnd and lastKind == "d" then
    -- Cut after the last capture: whatever follows it (the closing full stop) isn't required.
    local cut = 0
    for _, marker in ipairs({ "(.+)", "(%d+)" }) do
      local from = 1
      while true do
        local _, stop = pattern:find(marker, from, true)
        if not stop then
          break
        end
        cut, from = math.max(cut, stop), stop + 1
      end
    end
    return "^" .. pattern:sub(1, cut), order
  end
  return "^" .. pattern .. "$", order
end

-- The arguments of a message, by argument number ({ [1] = ..., [2] = ... }), or nil if it doesn't
-- match. Allocates only on a match, so it is cheap for the many messages that aren't wanted.
function ns.MatchMessage(message, pattern, order)
  local c1, c2, c3, c4 = message:match(pattern)
  if c1 == nil then
    return nil
  end
  local args = { [order[1]] = c1 }
  if c2 ~= nil then
    args[order[2]] = c2
  end
  if c3 ~= nil then
    args[order[3]] = c3
  end
  if c4 ~= nil then
    args[order[4]] = c4
  end
  return args
end

-- Patterns are built once, on the first message that needs them, and kept by the name of the
-- global string. A missing string gives `false`: that stat then stays at 0 without an error.
local cache = {}
function ns.GlobalPattern(name, nArgs, openEnd)
  local entry = cache[name]
  if entry == nil then
    local pattern, order = ns.MessagePattern(_G[name], nArgs, openEnd)
    entry = pattern and { pattern, order } or false
    cache[name] = entry
  end
  return entry and entry[1], entry and entry[2]
end

-- Forgets the built patterns (tests change the global strings).
function ns.ResetPatterns()
  cache = {}
end
