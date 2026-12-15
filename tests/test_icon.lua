-- The icon: the .toc and the minimap button point at a texture that exists and that the game
-- can load (power-of-two size, uncompressed 32-bit TGA). Run from the repo root:
--   lua5.1 tests/test_icon.lua
local wow = dofile("../wow-addon-kit/testing/wowstub.lua")
local t = wow.runner()

local function read(path)
  local f = assert(io.open(path, "rb"))
  local data = f:read("*a")
  f:close()
  return data
end

-- "Interface\AddOns\Countless\Media\icon" -> "Media/icon.tga" (the game adds the extension).
local function fileFor(gamePath)
  local rel = gamePath:match("^Interface\\AddOns\\Countless\\(.+)$")
  return rel and (rel:gsub("\\", "/") .. ".tga")
end

local function checkTexture(path)
  local header = read(path):sub(1, 18)
  t.eq(header:byte(3), 2, path .. ": uncompressed true-colour TGA")
  t.eq(header:byte(17), 32, path .. ": 32 bits per pixel")
  local width = header:byte(13) + header:byte(14) * 256
  local height = header:byte(15) + header:byte(16) * 256
  t.eq(width, height, path .. ": square")
  local n = width
  while n > 1 and n % 2 == 0 do
    n = n / 2
  end
  t.eq(n, 1, path .. ": power of two")
end

t.test(".toc IconTexture points at a valid texture", function()
  local path = read("Countless.toc"):match("## IconTexture: ([^\r\n]+)")
  t.eq(path ~= nil, true, "IconTexture line")
  local file = fileFor(path)
  t.eq(file, "Media/icon.tga", "file")
  checkTexture(file)
end)

t.test("the minimap button uses the same texture", function()
  local src = read("Broker.lua")
  local path = src:match('icon = "([^"]+)"'):gsub("\\\\", "\\")
  t.eq(fileFor(path), "Media/icon.tga", "file")
end)

t.done()
