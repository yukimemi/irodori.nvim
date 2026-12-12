local api = vim.api
local M = {}
local state

local levels = {
  [vim.log.levels.TRACE] = { name = "TRACE", hl = "Comment" },
  [vim.log.levels.DEBUG] = { name = "DEBUG", hl = "DiagnosticHint" },
  [vim.log.levels.INFO] = { name = "INFO", hl = "DiagnosticInfo" },
  [vim.log.levels.WARN] = { name = "WARN", hl = "DiagnosticWarn" },
  [vim.log.levels.ERROR] = { name = "ERROR", hl = "DiagnosticError" },
}

local history_command = "IrodoriNotifications"
local history_command_has_callback = vim.fn.has("nvim-0.12") == 1
local history_command_serial = 0

local defaults = {
  position = "top-right",
  timeout = 4000,
  max_width = 50,
  max_height = 6,
  max_visible = 4,
  history_limit = 100,
  border = "rounded",
  icons = {},
  highlights = {},
  format = function(entry)
    return entry.message
  end,
}

local function without_autocmds(fn)
  return function(arg)
    return vim._with({ noautocmd = true }, function()
      return fn(arg)
    end)
  end
end

local function close(entry)
  if entry.win and api.nvim_win_is_valid(entry.win) then
    api.nvim_win_close(entry.win, true)
  end
  entry.win = nil
end

local dispose = without_autocmds(function(entry)
  close(entry)
  if entry.timer and not entry.timer:is_closing() then
    entry.timer:stop()
    entry.timer:close()
  end
  if entry.buf and api.nvim_buf_is_valid(entry.buf) then
    api.nvim_buf_delete(entry.buf, { force = true })
  end
end)

local function remove(s, index)
  dispose(table.remove(s.visible, index))
end

local function geometry(s)
  local top = vim.o.showtabline == 2 or (vim.o.showtabline == 1 and #api.nvim_list_tabpages() > 1)
  local first = top and 1 or 0
  local last = vim.o.lines - math.max(1, vim.o.cmdheight) - (vim.o.laststatus > 0 and 1 or 0)
  return first, last, math.min(s.config.max_width, vim.o.columns - 4)
end

local function window_config(s, entry, width, height, row)
  local left = s.config.position:sub(-4) == "left"
  return {
    relative = "editor",
    row = row,
    col = left and 1 or vim.o.columns - width - 3,
    width = width,
    height = height,
    style = "minimal",
    border = s.config.border,
    title = entry.title,
    title_pos = "left",
    focusable = false,
    zindex = 60,
  }
end

local reflow = without_autocmds(function(s)
  local first, last, max_width = geometry(s)
  local bottom = s.config.position:sub(1, 6) == "bottom"
  local cursor = bottom and last or first
  local tab = api.nvim_get_current_tabpage()
  for i = #s.visible, 1, -1 do
    local entry = s.visible[i]
    local available = bottom and cursor - first or last - cursor
    if not api.nvim_buf_is_valid(entry.buf) then
      remove(s, i)
    elseif max_width < 1 or available < 3 then
      close(entry)
    else
      local width = math.min(max_width, entry.width)
      local config = window_config(s, entry, width, 1, first)
      if entry.win and api.nvim_win_is_valid(entry.win) and api.nvim_win_get_tabpage(entry.win) ~= tab then
        close(entry)
      end
      if not entry.win or not api.nvim_win_is_valid(entry.win) then
        entry.win = api.nvim_open_win(entry.buf, false, vim.tbl_extend("force", config, { noautocmd = true }))
        vim.wo[entry.win].wrap = true
        vim.wo[entry.win].winhighlight = "Normal:NormalFloat,FloatBorder:" .. entry.hl .. ",FloatTitle:" .. entry.hl
      else
        api.nvim_win_set_config(entry.win, config)
      end
      local wanted = math.min(s.config.max_height, api.nvim_win_text_height(entry.win, {}).all)
      if wanted + 2 > available and i < #s.visible then
        close(entry)
      else
        local height = math.min(wanted, available - 2)
        config.height = height
        config.row = bottom and cursor - height - 2 or cursor
        api.nvim_win_set_config(entry.win, config)
        cursor = cursor + (bottom and -1 or 1) * (height + 3)
      end
    end
  end
end)

local create_buffer = without_autocmds(function(lines)
  local buf = api.nvim_create_buf(false, true)
  api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].bufhidden = "hide"
  vim.bo[buf].modifiable = false
  return buf
end)

local show_history = without_autocmds(function()
  local history = state.history
  local lines = {}
  for i = #history, 1, -1 do
    local entry = history[i]
    if i < #history then
      lines[#lines + 1] = ""
    end
    lines[#lines + 1] = os.date("%Y-%m-%d %H:%M:%S", entry.time) .. "  " .. vim.fn.strtrans(entry.title)
    vim.list_extend(lines, vim.split(entry.message, "\n", { plain = true }))
  end
  if #lines == 0 then
    lines[1] = "No notifications in this session."
  end

  local buf = create_buffer(lines)
  vim.bo[buf].bufhidden = "wipe"
  vim.keymap.set("n", "q", vim.cmd.close, { buffer = buf, desc = "Close notification history" })
  api.nvim_open_win(buf, true, { split = "below", win = -1, noautocmd = true })
end)

local function record(s, message, level, opts)
  local info = levels[level] or levels[vim.log.levels.INFO]
  local entry = { message = tostring(message), level = level, title = opts.title or info.name, time = os.time() }
  local history = s.history
  history[#history + 1] = entry
  if #history > s.config.history_limit then
    table.remove(history, 1)
  end
  local ok, text = pcall(s.config.format, vim.deepcopy(entry))
  if not ok or (text ~= nil and type(text) ~= "string") then
    text = entry.message
  end
  if text == nil then
    return
  end
  local icon = s.config.icons[level]
  local title = " " .. (icon and icon .. " " or "") .. vim.fn.strtrans(entry.title) .. " "
  local lines = vim.split(text, "\n", { plain = true })
  local width = vim.fn.strdisplaywidth(title)
  for i, line in ipairs(lines) do
    lines[i] = vim.fn.strtrans(line)
    width = math.max(width, vim.fn.strdisplaywidth(lines[i]))
  end
  local buf = create_buffer(lines)
  local toast = { buf = buf, title = title, width = math.max(1, width), hl = s.config.highlights[level] or info.hl }
  s.visible[#s.visible + 1] = toast
  while #s.visible > s.config.max_visible do
    remove(s, 1)
  end
  local timeout = opts.timeout or s.config.timeout
  if timeout > 0 then
    toast.timer = vim.defer_fn(function()
      if state ~= s then
        return
      end
      for i, item in ipairs(s.visible) do
        if item == toast then
          remove(s, i)
          reflow(s)
          break
        end
      end
    end, timeout)
  end
  reflow(s)
end

function M.history()
  return state and vim.deepcopy(state.history) or {}
end

function M.dismiss()
  if state then
    for i = #state.visible, 1, -1 do
      remove(state, i)
    end
  end
end

function M.stop()
  if not state then
    return
  end
  local s = state
  M.dismiss()
  state = nil
  if s.history_command_owner then
    local command = api.nvim_get_commands({})[history_command]
    if command and (command.callback or command.definition) == s.history_command_owner then
      api.nvim_del_user_command(history_command)
    end
  end
  if vim.notify == s.notify then
    vim.notify = s.previous
  end
end

function M.start(group, opts)
  local config = vim.tbl_extend("force", defaults, opts)
  assert(
    vim.tbl_contains({ "top-right", "top-left", "bottom-right", "bottom-left" }, config.position),
    "invalid notification position"
  )
  assert(vim.tbl_contains({ "rounded", "single", "double", "solid" }, config.border), "invalid notification border")
  for _, key in ipairs({ "max_width", "max_height", "max_visible" }) do
    assert(config[key] >= 1 and config[key] % 1 == 0, "invalid notification " .. key)
  end
  assert(config.history_limit >= 0 and config.history_limit % 1 == 0, "invalid notification history_limit")
  assert(config.timeout >= 0 and config.timeout % 1 == 0, "invalid notification timeout")
  local s = { config = config, previous = vim.notify, history = {}, visible = {} }
  if not api.nvim_get_commands({})[history_command] then
    local desc = "Show Irodori notification history"
    if not history_command_has_callback then
      -- Neovim 0.11 exposes the Lua command's description as its definition, but not its callback.
      history_command_serial = history_command_serial + 1
      desc = ("%s (registration %d)"):format(desc, history_command_serial)
    end
    api.nvim_create_user_command(history_command, show_history, { desc = desc, force = false })
    s.history_command_owner = history_command_has_callback and show_history or desc
  end
  state = s
  s.notify = function(message, level, opts_)
    level = level or vim.log.levels.INFO
    local options = { title = opts_ and opts_.title, timeout = opts_ and opts_.timeout }
    vim.schedule(function()
      if state == s then
        record(s, message, level, options)
      else
        s.previous(message, level, opts_)
      end
    end)
  end
  vim.notify = s.notify
  api.nvim_create_autocmd({ "VimResized", "TabEnter" }, {
    group = group,
    callback = function()
      if state == s then
        reflow(s)
      end
    end,
  })
end

return M
