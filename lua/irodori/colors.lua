local api = vim.api
local M = {}

local palette = {
  { "IrodoriModeNormal", "DiagnosticInfo", 0x7aa2f7, 12 },
  { "IrodoriModeInsert", "DiagnosticOk", 0x9ece6a, 10 },
  { "IrodoriModeVisual", "DiagnosticHint", 0xbb9af7, 13, "DiagnosticError" },
  { "IrodoriModeReplace", "DiagnosticError", 0xf7768e, 9 },
  { "IrodoriModeCommand", "DiagnosticWarn", 0xe0af68, 11 },
  { "IrodoriFilename", "DiagnosticHint", 0x7dcfff, 14 },
  { "IrodoriCursor", "DiagnosticWarn", 0xe0af68, 11 },
}

local ansi = {
  0x000000,
  0x800000,
  0x008000,
  0x808000,
  0x000080,
  0x800080,
  0x008080,
  0xc0c0c0,
  0x808080,
  0xff0000,
  0x00ff00,
  0xffff00,
  0x0000ff,
  0xff00ff,
  0x00ffff,
  0xffffff,
}

local function linear(channel)
  channel = channel / 255
  return channel <= 0.04045 and channel / 12.92 or ((channel + 0.055) / 1.055) ^ 2.4
end

local function dark(color)
  local r = math.floor(color / 65536) % 256
  local g = math.floor(color / 256) % 256
  local b = color % 256
  return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b) < 0.179
end

local function mix_channel(a, b, place)
  return math.floor((math.floor(a / place) % 256 + math.floor(b / place) % 256) / 2)
end

local function mix(a, b)
  return mix_channel(a, b, 65536) * 65536 + mix_channel(a, b, 256) * 256 + mix_channel(a, b, 1)
end

local function cube(channel)
  return channel == 0 and 0 or 55 + 40 * channel
end

local function cterm_dark(color)
  if color < 16 then
    return dark(ansi[color + 1])
  end
  if color >= 232 then
    return dark((8 + 10 * (color - 232)) * 0x010101)
  end
  local index = color - 16
  return dark(cube(math.floor(index / 36)) * 65536 + cube(math.floor(index / 6) % 6) * 256 + cube(index % 6))
end

local function apply()
  for _, entry in ipairs(palette) do
    local source = api.nvim_get_hl(0, { name = entry[2], link = false, create = false })
    local bg = source.fg or entry[3]
    local ctermbg = source.ctermfg or entry[4]
    if entry[5] then
      local second = api.nvim_get_hl(0, { name = entry[5], link = false, create = false })
      bg = source.fg and second.fg and mix(source.fg, second.fg) or entry[3]
      ctermbg = entry[4]
    end
    api.nvim_set_hl(0, entry[1], {
      fg = dark(bg) and 0xffffff or 0x000000,
      bg = bg,
      ctermfg = cterm_dark(ctermbg) and 15 or 0,
      ctermbg = ctermbg,
      bold = true,
    })
  end
  api.nvim_set_hl(0, "IrodoriTabActive", { link = "IrodoriFilename" })
end

local gui_colors = { fg = true, bg = true, sp = true, foreground = true, background = true, special = true }

local function normal_alias(key, value)
  if gui_colors[key] and type(value) == "string" then
    local alias = value:lower()
    if alias == "fg" or alias == "bg" then
      return alias
    end
  end
end

local function has_alias(spec)
  for key, value in pairs(spec) do
    if normal_alias(key, value) then
      return true
    end
  end
end

local function apply_aliased(name, spec, normal)
  local resolved = vim.tbl_extend("force", spec, {})
  for key, value in pairs(spec) do
    local alias = normal_alias(key, value)
    if alias then
      resolved[key] = normal[alias] or "NONE"
    end
  end
  api.nvim_set_hl(0, name, resolved)
end

local function apply_custom(highlights)
  local deferred
  for name, spec in pairs(highlights) do
    if has_alias(spec) then
      deferred = deferred or {}
      deferred[name:lower()] = name
    else
      api.nvim_set_hl(0, name, spec)
    end
  end
  if not deferred then
    return
  end

  -- Apply overrides on Normal's link chain before reading colors for dependents.
  local name, seen = "Normal", {}
  while name do
    local key = name:lower()
    if seen[key] then
      break
    end
    seen[key] = true
    local override = deferred[key]
    if override then
      apply_aliased(override, highlights[override], api.nvim_get_hl(0, { name = "Normal", link = false }))
      deferred[key] = nil
    end
    name = api.nvim_get_hl(0, { name = name, create = false }).link
  end
  if next(deferred) then
    local normal = api.nvim_get_hl(0, { name = "Normal", link = false })
    for _, override in pairs(deferred) do
      apply_aliased(override, highlights[override], normal)
    end
  end
end

function M.start(group, highlights)
  local function refresh()
    apply()
    if highlights then
      apply_custom(highlights)
    end
  end
  refresh()
  api.nvim_create_autocmd("ColorScheme", { group = group, callback = refresh })
end

return M
