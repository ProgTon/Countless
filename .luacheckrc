-- Based on ../wow-addon-kit/config/luacheckrc.template
std = "lua51"
max_line_length = 120
codes = true

ignore = {
  "112", -- mutating an undefined global (e.g. SlashCmdList["X"] = ...)
  "113", -- accessing an undefined global (left to LuaLS + ForeverAPI)
  "212/self", -- unused self argument
}

-- Globals Countless defines on purpose. Everything else lives in the addon namespace.
globals = {
  "CountlessDB",
  "CountlessCharDB",
  "SLASH_COUNTLESS1",
  "SLASH_COUNTLESS2",
}

files["tests/"] = {
  globals = { "CountlessDB", "CountlessCharDB" },
  allow_defined = true, -- tests replace parts of the fake WoW API
}
