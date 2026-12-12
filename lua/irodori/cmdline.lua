local api, fn = vim.api, vim.fn
local M = {}
local ns = api.nvim_create_namespace("irodori.cmdline")
local cmdline_anchor = fn.has("nvim-0.12") == 1
local state

local defaults = {
  width = 64,
  row = 0.25,
  max_height = 6,
  border = "rounded",
  icons = {},
  titles = { [":"] = "Command", ["/"] = "Search", ["?"] = "Search backward", ["="] = "Expression" },
  highlights = {
    [":"] = "DiagnosticInfo",
    ["/"] = "DiagnosticHint",
    ["?"] = "DiagnosticHint",
    ["="] = "DiagnosticWarn",
  },
  normal_hl = "NormalFloat",
}

local function dispose(s)
  if s.win and api.nvim_win_is_valid(s.win) then
    api.nvim_win_close(s.win, true)
  end
  if s.buf and api.nvim_buf_is_valid(s.buf) then
    api.nvim_buf_delete(s.buf, { force = true })
  end
  s.win, s.buf, s.window_config = nil, nil, nil
end

local function content_text(content)
  if #content == 1 then
    return content[1][2]
  end
  local parts = {}
  for i, chunk in ipairs(content) do
    parts[i] = chunk[2]
  end
  return table.concat(parts)
end

local function current(s)
  local level = 0
  for n in pairs(s.levels) do
    level = math.max(level, n)
  end
  return s.levels[level]
end

local function geometry(config, height, title)
  local columns, lines = vim.o.columns, vim.o.lines
  local top = (vim.o.showtabline == 2 or (vim.o.showtabline == 1 and #api.nvim_list_tabpages() > 1)) and 1 or 0
  local bottom = math.max(top + 1, lines - math.max(1, vim.o.cmdheight) - (vim.o.laststatus > 0 and 1 or 0))
  local border = columns >= 3 and bottom - top >= 3 and 2 or 0
  local width = math.min(config.width, math.max(1, columns - border))
  height = math.min(height, config.max_height, bottom - top - border)
  local window = {
    relative = "editor",
    row = top + math.floor((bottom - top - height - border) * config.row),
    col = math.floor((columns - width - border) / 2),
    width = width,
    height = height,
    style = "minimal",
    border = border == 2 and config.border or "none",
    hide = false,
    focusable = false,
    zindex = 70,
  }
  if border == 2 then
    window.title = title
    window.title_pos = "left"
  end
  if cmdline_anchor then
    window._cmdline_offset = 1
  elseif fn.pumvisible() == 1 then
    -- On 0.11 the native cmdline completion menu is anchored to the top of the editor.
    local pum = fn.pum_getpos()
    if pum.row and window.row < pum.row + pum.height and window.row + height + border > pum.row then
      window.row = math.max(top, math.min(bottom - height - border, pum.row + pum.height))
    end
  end
  return window
end

local function configure(s, window, hl)
  if not s.win or not api.nvim_win_is_valid(s.win) then
    s.win = api.nvim_open_win(s.buf, false, vim.tbl_extend("force", window, { noautocmd = true }))
    vim.wo[s.win].wrap = true
    vim.wo[s.win].smoothscroll = true
    vim.wo[s.win].linebreak = false
    vim.wo[s.win].breakindent = false
    vim.wo[s.win].showbreak = ""
    vim.wo[s.win].scrolloff = 0
    vim.wo[s.win].list = false
    vim.wo[s.win].spell = false
    vim.wo[s.win].conceallevel = 0
    vim.wo[s.win].rightleft = false
  elseif not vim.deep_equal(s.window_config, window) then
    api.nvim_win_set_config(s.win, window)
  end
  s.window_config = window
  local winhl = "Normal:"
    .. s.config.normal_hl
    .. ",FloatBorder:"
    .. hl
    .. ",FloatTitle:"
    .. hl
    .. ",Search:,CurSearch:,IncSearch:"
  if vim.wo[s.win].winhighlight ~= winhl then
    vim.wo[s.win].winhighlight = winhl
  end
end

local function render(s)
  local entry = current(s)
  if not entry then
    dispose(s)
    return
  end
  if s.win and api.nvim_win_is_valid(s.win) and api.nvim_win_get_tabpage(s.win) ~= api.nvim_get_current_tabpage() then
    dispose(s)
  end
  if not s.buf or not api.nvim_buf_is_valid(s.buf) then
    s.buf = api.nvim_create_buf(false, true)
    vim.bo[s.buf].bufhidden = "hide"
    vim.bo[s.buf].undolevels = -1
  end
  local config = s.config
  local kind = entry.firstc
  local hl = config.highlights[kind] or "DiagnosticInfo"
  local icon = config.icons[kind]
  local title = fn.strtrans(" " .. (icon and icon .. " " or "") .. (config.titles[kind] or "Input") .. " ")
  local lines = {}
  for _, content in ipairs(s.block) do
    lines[#lines + 1] = " :" .. fn.strtrans(content_text(content))
  end
  local prompt_row = #lines
  local prefix = " " .. kind .. entry.prompt .. string.rep(" ", entry.indent)
  for _, line in ipairs(vim.split(prefix, "\n", { plain = true })) do
    lines[#lines + 1] = fn.strtrans(line)
  end
  local prompt_end = #lines[#lines]
  local raw = content_text(entry.content)
  local pos = math.min(entry.pos, #raw)
  local before, after = fn.strtrans(raw:sub(1, pos)), raw:sub(pos + 1)
  if entry.special then
    after = entry.special .. (entry.shift and after or fn.strcharpart(after, 1))
  end
  local cursor = { #lines, prompt_end + #before }
  lines[#lines] = lines[#lines] .. before .. fn.strtrans(after) .. " "
  api.nvim_buf_set_lines(s.buf, 0, -1, false, lines)
  api.nvim_buf_clear_namespace(s.buf, ns, 0, -1)
  api.nvim_buf_set_extmark(s.buf, ns, prompt_row, 0, {
    end_row = #lines - 1,
    end_col = prompt_end,
    hl_group = entry.hl_id > 0 and entry.hl_id or hl,
  })
  if not entry.special then
    local col = prompt_end
    for _, chunk in ipairs(entry.content) do
      local last = col + #fn.strtrans(chunk[2])
      if chunk[3] and chunk[3] > 0 and last > col then
        api.nvim_buf_set_extmark(s.buf, ns, #lines - 1, col, { end_col = last, hl_group = chunk[3] })
      end
      col = last
    end
  end
  configure(s, geometry(config, s.window_config and s.window_config.height or 1, title), hl)
  local height = api.nvim_win_text_height(s.win, {}).all
  configure(s, geometry(config, height, title), hl)
  api.nvim_win_set_cursor(s.win, cursor)
  api.nvim__redraw({ win = s.win, cursor = true, flush = true })
end

function M.stop()
  if not state then
    return
  end
  local s = state
  state = nil
  s.before_wait:close()
  vim.ui_detach(ns)
  vim._with({ noautocmd = true }, function()
    dispose(s)
  end)
end

local function render_now(s)
  if state ~= s or s.native_level or s.rendering or s.failed then
    return
  end
  s.rendering = true
  local ok, err = pcall(vim._with, { noautocmd = true }, function()
    render(s)
  end)
  s.rendering = false
  if not ok then
    s.failed = true
    -- Detach outside the UI callback, so iteration over UI subscribers is safe.
    vim.schedule(function()
      if state == s then
        M.stop()
        api.nvim_echo({ { "irodori: command line renderer disabled: " .. tostring(err), "WarningMsg" } }, true, {})
      end
    end)
  end
end

local function editing_locked()
  -- Setting the current window to itself is a no-op unless textlock rejects it.
  return not pcall(api.nvim_set_current_win, 0)
end

local function schedule(s)
  if s.pending then
    return
  end
  s.pending = true
  vim.schedule(function()
    s.pending = false
    -- Older Neovim versions can emit UI events even under textlock.
    -- Let the before-wait check switch such prompts to native rendering.
    if not s.native_level and not (fn.getcmdtype() == "@" and editing_locked()) then
      render_now(s)
    end
  end)
end

local handlers = {}

function handlers.cmdline_show(s, content, pos, firstc, prompt, indent, level, hl_id)
  s.levels[level] =
    { content = content, pos = pos, firstc = firstc, prompt = prompt, indent = indent, hl_id = hl_id or 0 }
end

function handlers.cmdline_pos(s, pos, level)
  if s.levels[level] then
    s.levels[level].pos = pos
  end
end

function handlers.cmdline_special_char(s, char, shift, level)
  if s.levels[level] then
    s.levels[level].special, s.levels[level].shift = char, shift
  end
end

function handlers.cmdline_hide(s, level)
  s.levels[level] = nil
end

function handlers.cmdline_block_show(s, lines)
  s.block = lines
end

function handlers.cmdline_block_append(s, line)
  s.block[#s.block + 1] = line
end

function handlers.cmdline_block_hide(s)
  s.block = {}
end

function M.start(group, opts)
  local config = vim.tbl_extend("force", defaults, opts)
  config.titles = vim.tbl_extend("force", defaults.titles, config.titles)
  config.highlights = vim.tbl_extend("force", defaults.highlights, config.highlights)
  assert(config.width >= 1 and config.width % 1 == 0, "invalid cmdline width")
  assert(config.max_height >= 1 and config.max_height % 1 == 0, "invalid cmdline max_height")
  assert(config.row >= 0 and config.row <= 1, "invalid cmdline row")
  assert(vim.tbl_contains({ "rounded", "single", "double", "solid" }, config.border), "invalid cmdline border")
  local uis = api.nvim_list_uis()
  if #uis == 0 then
    api.nvim_create_autocmd("UIEnter", {
      group = group,
      once = true,
      callback = function()
        M.start(group, opts)
      end,
    })
    return
  end
  for _, ui in ipairs(uis) do
    if ui.ext_cmdline or ui.ext_messages then
      return
    end
  end
  local s = { config = config, levels = {}, block = {}, before_wait = assert(vim.uv.new_prepare()) }
  state = s
  local function attach()
    vim.ui_attach(ns, { ext_cmdline = true }, function(event, ...)
      local handler = handlers[event]
      if state == s and handler then
        handler(s, ...)
        if event == "cmdline_hide" then
          s.checked_cmdline = false
        end
        local entry = current(s)
        -- Neovim flushes the command line before drawing the substitution preview.
        -- A delayed redraw cannot update the float while the preview is active.
        -- Literal-key and digraph input can also block scheduled work.
        local immediate = event == "cmdline_special_char"
          or (
            (event == "cmdline_show" or event == "cmdline_pos")
            and entry
            and entry.firstc == ":"
            and vim.o.inccommand ~= ""
          )
        if immediate and not s.rendering and not vim.in_fast_event() then
          render_now(s)
        else
          schedule(s)
        end
        return true
      end
    end)
  end
  local function use_native(level)
    s.native_level = level
    if s.win and api.nvim_win_is_valid(s.win) then
      api.nvim_win_set_config(s.win, { hide = true })
      s.window_config = nil
    end
    vim.ui_detach(ns)
  end
  local function restore_float()
    s.native_level = nil
    attach()
    render_now(s)
  end

  attach()
  api.nvim_create_autocmd("CmdlineEnter", {
    group = group,
    callback = function()
      if state ~= s then
        return
      end
      s.checked_cmdline = true
      if s.native_level == "untracked" and not editing_locked() then
        restore_float()
      elseif not s.native_level and vim.v.event.cmdtype == "@" and editing_locked() then
        use_native(vim.v.event.cmdlevel)
      end
    end,
  })
  api.nvim_create_autocmd("CmdlineLeave", {
    group = group,
    pattern = "@",
    callback = function()
      local level = vim.v.event.cmdlevel
      if state == s and s.native_level == level then
        vim.schedule(function()
          if state == s and s.native_level == level then
            restore_float()
          end
        end)
      end
    end,
  })
  -- :noautocmd suppresses both prompt lifecycle events. Check when the event
  -- loop is about to wait rather than polling on a timer or waiting for a key.
  s.before_wait:start(function()
    local in_cmdline = api.nvim_get_mode().mode == "c"
    if in_cmdline and not s.checked_cmdline and not s.native_level then
      s.checked_cmdline = true
      vim.schedule(function()
        if state == s and not s.native_level and fn.getcmdtype() == "@" and editing_locked() then
          -- A detached UI does not receive the prompt's eventual hide event.
          s.levels = {}
          use_native("untracked")
        end
      end)
    elseif not in_cmdline then
      s.checked_cmdline = false
      if s.native_level == "untracked" then
        vim.schedule(function()
          if state == s and s.native_level == "untracked" and fn.getcmdtype() == "" then
            restore_float()
          end
        end)
      end
    end
  end)
  api.nvim_create_autocmd({ "VimResized", "TabEnter" }, {
    group = group,
    callback = function()
      if state == s and current(s) then
        schedule(s)
      end
    end,
  })
end

return M
