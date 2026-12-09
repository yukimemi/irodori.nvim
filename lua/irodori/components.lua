local api = vim.api
local M = {}
local diagnostics = {}
local diagnostic_labels = {}
local buffers
local buffer_label
local vcs

local modes = {
  n = { "NORMAL", "IrodoriModeNormal" },
  i = { "INSERT", "IrodoriModeInsert" },
  v = { "VISUAL", "IrodoriModeVisual" },
  V = { "V-LINE", "IrodoriModeVisual" },
  ["\22"] = { "V-BLOCK", "IrodoriModeVisual" },
  s = { "SELECT", "IrodoriModeVisual" },
  S = { "S-LINE", "IrodoriModeVisual" },
  ["\19"] = { "S-BLOCK", "IrodoriModeVisual" },
  R = { "REPLACE", "IrodoriModeReplace" },
  c = { "COMMAND", "IrodoriModeCommand" },
  t = { "TERMINAL", "IrodoriModeInsert" },
  r = { "PROMPT", "IrodoriModeCommand" },
  ["!"] = { "SHELL", "IrodoriModeCommand" },
}

local severities = {
  { vim.diagnostic.severity.ERROR, "error", "E", "DiagnosticError" },
  { vim.diagnostic.severity.WARN, "warn", "W", "DiagnosticWarn" },
  { vim.diagnostic.severity.INFO, "info", "I", "DiagnosticInfo" },
  { vim.diagnostic.severity.HINT, "hint", "H", "DiagnosticHint" },
}

local function escape(text)
  return (vim.fn.strtrans(text):gsub("%%", "%%%%"))
end

local function diagnostic_format(buf)
  local counts = vim.diagnostic.count(buf)
  local parts = {}
  for _, severity in ipairs(severities) do
    local count = counts[severity[1]] or 0
    if count > 0 then
      parts[#parts + 1] = "%#" .. severity[4] .. "#" .. diagnostic_labels[severity[1]] .. count .. "%*"
    end
  end
  local format = { format = table.concat(parts, " ") }
  diagnostics[buf] = format
  return format
end

local function buffer_list()
  local result = {}
  for _, buf in ipairs(api.nvim_list_bufs()) do
    if vim.bo[buf].buflisted then
      local name = api.nvim_buf_get_name(buf)
      name = name == "" and "[No Name]" or vim.fs.basename(name)
      local label = buffer_label and buffer_label(buf, name) or name
      result[#result + 1] = {
        buf = buf,
        label = escape(label),
      }
    end
  end
  buffers = result
  return result
end

M.items = {
  mode = function(ctx)
    if not ctx.active then
      return
    end
    local mode = api.nvim_get_mode().mode
    local entry = modes[mode:sub(1, 1)]
    return { text = " " .. (entry and entry[1] or mode) .. " ", hl = entry and entry[2] or "IrodoriModeNormal" }
  end,
  filename = { format = "%<%t%m%r" },
  filepath = { format = "%<%f%m%r" },
  filetype = { format = "%y" },
  position = { format = "%l:%c" },
  progress = { format = "%p%%" },
  sign = { format = "%s" },
  fold = { format = "%C" },
  number = { format = "%=%(%l %)" },
  vcs = function(ctx)
    return vcs.get(ctx)
  end,
  diagnostics = function(ctx)
    return diagnostics[ctx.buf] or diagnostic_format(ctx.buf)
  end,
  buffers = function(ctx)
    local parts = {}
    for _, item in ipairs(buffers or buffer_list()) do
      local hl = item.buf == ctx.buf and "IrodoriTabActive" or "TabLine"
      local modified = vim.bo[item.buf].modified and "+" or ""
      parts[#parts + 1] = "%#"
        .. hl
        .. "#%"
        .. item.buf
        .. "@v:lua.require'irodori'._select_buffer@ "
        .. item.label
        .. modified
        .. " %X%*"
    end
    return { format = table.concat(parts) }
  end,
  tabs = function()
    local tabs = api.nvim_list_tabpages()
    if #tabs < 2 then
      return
    end
    local current = api.nvim_get_current_tabpage()
    local parts = {}
    for i, tab in ipairs(tabs) do
      local hl = tab == current and "IrodoriTabActive" or "TabLine"
      parts[#parts + 1] = "%#" .. hl .. "#%" .. i .. "T " .. i .. " %T%*"
    end
    return { format = table.concat(parts) }
  end,
}

function M.start(group, used, config)
  config = config or {}
  diagnostics, buffers = {}, nil
  buffer_label = config.buffers and config.buffers.label
  if used.vcs then
    vcs = require("irodori.vcs")
    vcs.start(group, config.vcs)
  end
  if used.diagnostics then
    local labels = config.diagnostics and config.diagnostics.labels
    for _, severity in ipairs(severities) do
      local label = labels and labels[severity[2]]
      diagnostic_labels[severity[1]] = label ~= nil and escape(label) or severity[3]
    end
    api.nvim_create_autocmd("DiagnosticChanged", {
      group = group,
      callback = function(event)
        diagnostic_format(event.buf)
        vim.cmd.redrawstatus()
      end,
    })
    api.nvim_create_autocmd("BufWipeout", {
      group = group,
      callback = function(event)
        diagnostics[event.buf] = nil
      end,
    })
  end
  if used.buffers then
    local function invalidate()
      buffers = nil
    end
    local events = { "BufAdd", "BufDelete", "BufWipeout", "BufFilePost" }
    if buffer_label then
      events[#events + 1] = "FileType"
    end
    api.nvim_create_autocmd(events, {
      group = group,
      callback = invalidate,
    })
    api.nvim_create_autocmd("OptionSet", {
      group = group,
      pattern = "buflisted",
      callback = invalidate,
    })
  end
end

return M
