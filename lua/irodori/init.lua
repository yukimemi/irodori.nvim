local M = {}
local api = vim.api

local defaults = {
  statusline = {
    left = { "mode", { format = " %<%t%m%r ", hl = "IrodoriFilename" }, "vcs" },
    right = { "diagnostics", "filetype", "progress", { format = " %l:%c ", hl = "IrodoriCursor" } },
    laststatus = 3,
  },
  tabline = {
    left = { "buffers" },
    right = { "tabs" },
    showtabline = 2,
  },
  winbar = { left = { "filepath" } },
  statuscolumn = {
    left = { "sign", "fold", "number" },
    separator = "",
  },
}

local layouts = {}
local saved = {}
local columns = {}
local group

local function escape(text)
  return (vim.fn.strtrans(text):gsub("%%", "%%%%"))
end

local function encode(value)
  if value == nil or value == false then
    return ""
  end
  if type(value) == "string" then
    return escape(value)
  end
  local format = value.format or escape(value.text or "")
  if format ~= "" and value.hl then
    return "%#" .. value.hl .. "#" .. format .. "%*"
  end
  return format
end

local function section(items, components, used)
  local result = {}
  local dynamic = false
  for _, item in ipairs(items or {}) do
    if type(item) == "string" then
      local name = item
      item = assert(components[name], "irodori: unknown component: " .. name)
      used[name] = true
    end
    if type(item) == "function" then
      dynamic = true
      result[#result + 1] = item
    else
      result[#result + 1] = encode(item)
    end
  end
  return result, dynamic
end

local function render_section(items, ctx, separator)
  local parts = {}
  for _, item in ipairs(items) do
    local value = type(item) == "function" and encode(item(ctx)) or item
    if value ~= "" then
      parts[#parts + 1] = value
    end
  end
  return table.concat(parts, separator)
end

local function render(layout, ctx)
  local left = render_section(layout.left, ctx, layout.separator)
  local center = render_section(layout.center, ctx, layout.separator)
  local right = render_section(layout.right, ctx, layout.separator)
  if center ~= "" then
    return left .. "%=" .. center .. "%=" .. right
  end
  return right ~= "" and (left .. "%=" .. right) or left
end

function M._render(surface)
  local layout = layouts[surface]
  if not layout then
    return ""
  end
  local current = api.nvim_get_current_win()
  local win = surface == "tabline" and current or (vim.g.statusline_winid or current)
  local ctx = {
    surface = surface,
    win = win,
    buf = api.nvim_win_get_buf(win),
    active = win == current,
    width = surface == "tabline" and vim.o.columns or api.nvim_win_get_width(win),
  }
  if surface == "statusline" and vim.o.laststatus == 3 then
    ctx.width = vim.o.columns
  elseif surface == "statuscolumn" then
    ctx.lnum, ctx.relnum, ctx.virtnum = vim.v.lnum, vim.v.relnum, vim.v.virtnum
  end
  return render(layout, ctx)
end

local function compile(surface, config, components, used)
  local left, ld = section(config.left, components, used)
  local center, cd = section(config.center, components, used)
  local right, rd = section(config.right, components, used)
  local layout = {
    left = left,
    center = center,
    right = right,
    separator = escape(config.separator or " "),
  }
  if ld or cd or rd then
    layouts[surface] = layout
    return "%!v:lua.require'irodori'._render('" .. surface .. "')"
  end
  return render(layout)
end

local function set_global(name, value)
  saved[name] = { previous = vim.go[name], value = value }
  vim.go[name] = value
end

local function set_column(win, value)
  columns[win] = api.nvim_get_option_value("statuscolumn", { win = win, scope = "local" })
  api.nvim_set_option_value("statuscolumn", value, { win = win, scope = "local" })
end

function M.disable()
  if group then
    api.nvim_del_augroup_by_id(group)
    group = nil
  end
  local vcs = package.loaded["irodori.vcs"]
  if vcs then
    vcs.stop()
  end
  local notifications = package.loaded["irodori.notify"]
  if notifications then
    notifications.stop()
  end
  local cmdline = package.loaded["irodori.cmdline"]
  if cmdline then
    cmdline.stop()
  end
  local column = saved.statuscolumn
  if column then
    for _, win in ipairs(api.nvim_list_wins()) do
      if api.nvim_get_option_value("statuscolumn", { win = win, scope = "local" }) == column.value then
        api.nvim_set_option_value("statuscolumn", columns[win] or column.previous, { win = win, scope = "local" })
      end
    end
  end
  for name, entry in pairs(saved) do
    if vim.go[name] == entry.value then
      vim.go[name] = entry.previous
    end
  end
  saved, columns, layouts = {}, {}, {}
end

function M.setup(opts)
  M.disable()
  opts = opts or {}
  local components = require("irodori.components")
  local used = {}
  group = api.nvim_create_augroup("Irodori", { clear = true })
  require("irodori.colors").start(group, opts.highlights)
  for surface, default in pairs(defaults) do
    local config = opts[surface]
    if config ~= false and (type(config) ~= "table" or config.enabled ~= false) then
      config = vim.tbl_extend("force", default, config or {})
      local format = compile(surface, config, components.items, used)
      set_global(surface, format)
      if surface == "statusline" then
        set_global("laststatus", config.laststatus)
      elseif surface == "tabline" then
        set_global("showtabline", config.showtabline)
      elseif surface == "statuscolumn" then
        for _, win in ipairs(api.nvim_list_wins()) do
          set_column(win, format)
        end
      end
    end
  end
  components.start(group, used, opts.components)
  if opts.notifications == true or (type(opts.notifications) == "table" and opts.notifications.enabled ~= false) then
    require("irodori.notify").start(group, type(opts.notifications) == "table" and opts.notifications or {})
  end
  if opts.cmdline == true or (type(opts.cmdline) == "table" and opts.cmdline.enabled ~= false) then
    require("irodori.cmdline").start(group, type(opts.cmdline) == "table" and opts.cmdline or {})
  end
end

function M._select_buffer(buf, _, button)
  if button == "l" and api.nvim_buf_is_valid(buf) then
    api.nvim_set_current_buf(buf)
  end
end

return M
