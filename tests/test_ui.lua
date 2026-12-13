local child = MiniTest.new_child_neovim()
local expect = MiniTest.expect
local T = MiniTest.new_set({
  hooks = {
    pre_case = function()
      child.restart({ "-u", "NONE" })
      child.lua([[vim.opt.rtp:prepend(vim.fn.getcwd()); vim.o.columns = 100; vim.o.lines = 24]])
    end,
    post_case = child.stop,
  },
})

local function contains(text, fragment)
  expect.equality(text:find(fragment, 1, true) ~= nil, true)
end

local function line(row)
  return table.concat(child.get_screenshot().text[row])
end

local function status()
  return child.lua_get([[vim.api.nvim_eval_statusline(vim.o.statusline, {maxwidth = 100}).str]])
end

local function status_group(name)
  local highlights = child.lua_get([[vim.api.nvim_eval_statusline(vim.o.statusline, {
    maxwidth = 100, highlights = true,
  }).highlights]])
  for _, hl in ipairs(highlights) do
    if hl.group == name or vim.tbl_contains(hl.groups or {}, name) then
      return true
    end
  end
  return false
end

T["default surfaces render and buffer labels are clickable"] = function()
  child.api.nvim_buf_set_name(0, "alpha%name.lua")
  child.cmd("badd beta.lua")
  child.lua([[vim.bo.filetype = 'lua'; vim.wo.number = true; require('irodori').setup()]])
  child.api.nvim_buf_set_lines(0, 0, -1, false, { "first", "second" })
  child.cmd("redraw!")
  local top = line(1)
  contains(top, "alpha%name.lua+")
  contains(top, "beta.lua")
  contains(line(2), "alpha%name.lua")
  contains(line(3), "1 first")
  contains(line(23), "NORMAL")
  contains(line(23), "[lua]")
  local col = assert(top:find("beta.lua", 1, true)) - 1
  child.api.nvim_input_mouse("left", "press", "", 0, 0, col)
  child.api.nvim_input_mouse("left", "release", "", 0, 0, col)
  expect.equality(
    vim.wait(1000, function()
      return child.lua_get("vim.fn.expand('%:t')") == "beta.lua"
    end),
    true
  )
  child.cmd("file renamed.lua")
  contains(line(1), "renamed.lua")
end

T["custom buffer labels follow filetype, stay clickable, and reset on setup"] = function()
  child.api.nvim_buf_set_name(0, "alpha%name.lua")
  child.cmd("badd beta.md")
  child.lua([[
    vim.bo.filetype = 'lua'
    require('irodori').setup({
      components = {
        buffers = {
          label = function(buf, name)
            local ft = vim.bo[buf].filetype
            if ft ~= '' then return '[' .. ft .. '%] ' .. name end
          end,
        },
      },
    })
  ]])
  local top = line(1)
  contains(top, "[lua%] alpha%name.lua")
  contains(top, "beta.md")
  local col = assert(top:find("beta.md", 1, true)) - 1
  child.api.nvim_input_mouse("left", "press", "", 0, 0, col)
  child.api.nvim_input_mouse("left", "release", "", 0, 0, col)
  expect.equality(
    vim.wait(1000, function()
      return child.lua_get("vim.fn.expand('%:t')") == "beta.md"
    end),
    true
  )
  child.lua([[vim.bo.filetype = 'markdown']])
  child.api.nvim_buf_set_lines(0, 0, -1, false, { "modified" })
  child.cmd("redraw!")
  contains(line(1), "[markdown%] beta.md+")
  child.cmd("file renamed.md")
  contains(line(1), "[markdown%] renamed.md+")
  child.lua([[require('irodori').setup()]])
  top = line(1)
  contains(top, "renamed.md+")
  expect.equality(top:find("[markdown%]", 1, true), nil)
end

T["custom diagnostic labels are literal, retain highlights, and refresh counts"] = function()
  child.lua([[
    require('irodori').setup({
      components = {diagnostics = {labels = {error = 'ERR% ', warn = ''}}},
    })
    vim.g.test_diagnostics = vim.api.nvim_create_namespace('test-labels')
    vim.diagnostic.set(vim.g.test_diagnostics, 0, {
      {lnum = 0, col = 0, severity = vim.diagnostic.severity.ERROR, message = 'bad'},
      {lnum = 0, col = 0, severity = vim.diagnostic.severity.WARN, message = 'warn'},
      {lnum = 0, col = 0, severity = vim.diagnostic.severity.INFO, message = 'info'},
    })
  ]])
  contains(status(), "ERR% 1 1 I1")
  expect.equality(status_group("DiagnosticError"), true)
  expect.equality(status_group("DiagnosticWarn"), true)
  child.lua([[
    vim.diagnostic.set(vim.g.test_diagnostics, 0, {
      {lnum = 0, col = 0, severity = vim.diagnostic.severity.ERROR, message = 'bad'},
      {lnum = 0, col = 0, severity = vim.diagnostic.severity.ERROR, message = 'worse'},
    })
  ]])
  contains(status(), "ERR% 2")
  expect.equality(status():find("I1", 1, true), nil)
  child.lua([[require('irodori').setup()]])
  contains(status(), "E2")
  expect.equality(status():find("ERR%", 1, true), nil)
end

T["default accents use contrasting colors and follow the current mode"] = function()
  child.lua([[
    vim.cmd.colorscheme('default')
    local hl = vim.api.nvim_set_hl
    hl(0, 'DiagnosticInfo', {fg = 0x123456, ctermfg = 12})
    hl(0, 'DiagnosticOk', {fg = 0x9ece6a, ctermfg = 8})
    hl(0, 'DiagnosticHint', {fg = 0x8bd5ca, ctermfg = 14})
    hl(0, 'DiagnosticWarn', {fg = 0xfce094, ctermfg = 220})
    hl(0, 'DiagnosticError', {fg = 0xf7768e, ctermfg = 9})
    vim.cmd('file alpha.lua')
    vim.cmd('badd beta.lua')
    vim.api.nvim_buf_set_lines(0, 0, -1, false, {'one'})
    require('irodori').setup()
    vim.cmd('redraw!')
  ]])
  local colors = child.lua_get([[(function()
    local function get(name)
      local hl = vim.api.nvim_get_hl(0, {name = name, link = false})
      return {hl.fg, hl.bg, hl.ctermfg, hl.ctermbg}
    end
    return {get('IrodoriModeNormal'), get('IrodoriFilename'), get('IrodoriTabActive'),
      get('IrodoriCursor'), get('IrodoriModeVisual'), get('IrodoriModeInsert')}
  end)()]])
  expect.equality(colors, {
    { 0xffffff, 0x123456, 15, 12 },
    { 0x000000, 0x8bd5ca, 0, 14 },
    { 0x000000, 0x8bd5ca, 0, 14 },
    { 0x000000, 0xfce094, 0, 220 },
    { 0x000000, 0xc1a5ac, 0, 13 },
    { 0x000000, 0x9ece6a, 0, 8 },
  })
  local screenshot = child.get_screenshot()
  local function attr(row, text)
    local col = assert(table.concat(screenshot.text[row]):find(text, 1, true))
    return screenshot.attr[row][col]
  end
  expect.equality(attr(1, "alpha.lua") == attr(1, "beta.lua"), false)
  expect.equality(attr(23, "NORMAL") == attr(23, "alpha.lua"), false)
  expect.equality(attr(23, "alpha.lua") == attr(23, "1:1"), false)
  expect.equality(status_group("IrodoriModeNormal"), true)
  expect.equality(status_group("IrodoriFilename"), true)
  expect.equality(status_group("IrodoriCursor"), true)

  child.type_keys("i")
  contains(line(23), "INSERT")
  expect.equality(status_group("IrodoriModeInsert"), true)
  child.type_keys("<Esc>", "v")
  contains(line(23), "VISUAL")
  expect.equality(status_group("IrodoriModeVisual"), true)
end

T["default winbar preserves the native active and inactive foregrounds"] = function()
  child.lua([[
    vim.o.termguicolors = true
    vim.o.splitright = true
    vim.cmd('file first.lua')
    vim.cmd('vnew second.lua')
    vim.api.nvim_set_hl(0, 'WinBar', {fg = 0xffffff, bg = 0x111111})
    vim.api.nvim_set_hl(0, 'WinBarNC', {fg = 0x888888, bg = 0x111111})
    vim.api.nvim_set_hl(0, 'Directory', {fg = 0x00ffff})
    require('irodori').setup()
    vim.cmd('redraw!')
  ]])
  local screenshot = child.get_screenshot()
  local text = table.concat(screenshot.text[2])
  local first = assert(text:find("first.lua", 1, true))
  local second = assert(text:find("second.lua", 1, true))
  expect.equality(screenshot.attr[2][first] == screenshot.attr[2][second], false)
end

T["palette refreshes on colorscheme changes and stops refreshing when disabled"] = function()
  child.lua([[
    vim.api.nvim_set_hl(0, 'DiagnosticInfo', {fg = 0x123456})
    require('irodori').setup()
    vim.cmd.colorscheme('habamax')
  ]])
  local colors = child.lua_get([[(function()
    local hl = vim.api.nvim_get_hl
    return {hl(0, {name = 'IrodoriModeNormal'}).bg, hl(0, {name = 'DiagnosticInfo', link = false}).fg}
  end)()]])
  expect.equality(colors[1], colors[2])
  expect.equality(colors[1] == 0x123456, false)
  child.lua([[
    vim.api.nvim_set_hl(0, 'DiagnosticInfo', {ctermfg = 16})
    vim.api.nvim_exec_autocmds('ColorScheme', {})
  ]])
  local fallback = child.lua_get([[vim.api.nvim_get_hl(0, {name = 'IrodoriModeNormal'}).bg]])
  expect.equality(type(fallback), "number")
  expect.equality(child.lua_get([[vim.api.nvim_get_hl(0, {name = 'IrodoriModeNormal'}).ctermfg]]), 15)
  child.lua([[
    require('irodori').disable()
    vim.api.nvim_set_hl(0, 'DiagnosticInfo', {fg = 0x123456})
    vim.api.nvim_exec_autocmds('ColorScheme', {})
  ]])
  expect.equality(child.lua_get([[vim.api.nvim_get_hl(0, {name = 'IrodoriModeNormal'}).bg]]), fallback)
end

T["registered highlights override defaults and follow setup lifecycle"] = function()
  local function background(name)
    return child.lua_get("vim.api.nvim_get_hl(0, {name = ...}).bg", { name })
  end

  child.lua([[
    require('irodori').setup({
      highlights = { MyFile = { bg = 0x2a3044 }, IrodoriModeNormal = { bg = 0x123456 } },
      statusline = { left = { 'mode', { text = 'file', hl = 'MyFile' }, { text = 'ref', hl = 'Comment' } } },
    })
  ]])
  expect.equality(status_group("MyFile"), true)
  expect.equality(background("MyFile"), 0x2a3044)
  expect.equality(background("IrodoriModeNormal"), 0x123456)
  child.lua([[
    vim.cmd.highlight('clear MyFile')
    vim.api.nvim_set_hl(0, 'Comment', { bg = 0x654321 })
    vim.cmd.colorscheme('habamax')
  ]])
  expect.equality(background("MyFile"), 0x2a3044)
  expect.equality(background("IrodoriModeNormal"), 0x123456)
  expect.equality(background("Comment") == 0x654321, false)

  child.lua([[
    require('irodori').setup({ highlights = { MyFile = { bg = 0x345678 } } })
    vim.cmd.highlight('clear MyFile')
    vim.cmd.colorscheme('default')
  ]])
  expect.equality(background("MyFile"), 0x345678)
  child.lua([[
    require('irodori').disable()
    vim.cmd.highlight('clear MyFile')
    vim.cmd.colorscheme('habamax')
  ]])
  expect.equality(background("MyFile"), vim.NIL)
end

T["custom Normal color aliases follow transparent and linked colorschemes"] = function()
  child.lua([[
    vim.api.nvim_set_hl(0, 'Normal', { fg = 0xffffff, bg = 0x191b29 })
    require('irodori').setup({ highlights = { MyFile = { fg = 'FG', bg = 'bG', bold = true } } })
    vim.api.nvim_set_hl(0, 'Normal', { fg = 0xffffff })
    vim.api.nvim_exec_autocmds('ColorScheme', {})
  ]])
  local transparent = child.lua_get([[vim.api.nvim_get_hl(0, { name = 'MyFile' })]])
  expect.equality(transparent.fg, 0xffffff)
  expect.equality(transparent.bg, nil)
  expect.equality(transparent.bold, true)
  child.lua([[
    vim.api.nvim_set_hl(0, 'ThemeNormal', { fg = 0xabcdef, bg = 0x234567 })
    vim.api.nvim_set_hl(0, 'Normal', { link = 'ThemeNormal' })
    vim.api.nvim_exec_autocmds('ColorScheme', {})
  ]])
  local linked = child.lua_get([[vim.api.nvim_get_hl(0, { name = 'MyFile' })]])
  expect.equality(linked.fg, 0xabcdef)
  expect.equality(linked.bg, 0x234567)
end

T["registered Normal colors are applied before dependent aliases"] = function()
  child.lua([[
    vim.cmd.colorscheme('default')
    require('irodori').setup({
      highlights = { normal = { bg = 0x123456 }, MyFile = { bg = 'bg' } },
    })
    vim.cmd.colorscheme('habamax')
  ]])
  expect.equality(child.lua_get([[vim.api.nvim_get_hl(0, { name = 'MyFile' }).bg]]), 0x123456)
end

T["aliases see the configured target of a Normal link"] = function()
  child.lua([[
    vim.cmd.colorscheme('default')
    require('irodori').setup({
      highlights = {
        Normal = { link = 'ThemeNormal' },
        ThemeNormal = { bg = 0x654321 },
        MyFile = { bg = 'bg' },
      },
    })
    vim.cmd.colorscheme('habamax')
  ]])
  expect.equality(child.lua_get([[vim.api.nvim_get_hl(0, { name = 'MyFile' }).bg]]), 0x654321)
end

T["aliases see updated colors when Normal's link target also uses an alias"] = function()
  local function file_colors()
    return child.lua_get([[vim.api.nvim_get_hl(0, { name = 'MyFile' })]])
  end

  child.lua([[
    vim.api.nvim_set_hl(0, 'ThemeNormal', { fg = 0xabcdef, bg = 0x333333 })
    vim.api.nvim_set_hl(0, 'Normal', { link = 'ThemeNormal' })
    require('irodori').setup({
      highlights = {
        themenormal = { fg = 'fg', bg = 0x654321 },
        MyFile = { fg = 'fg', bg = 'bg' },
      },
    })
  ]])
  expect.equality(file_colors(), { fg = 0xabcdef, bg = 0x654321 })

  child.lua([[
    vim.api.nvim_set_hl(0, 'ThemeNormal', { fg = 0x123456, bg = 0x444444 })
    vim.api.nvim_set_hl(0, 'ThemeNormalLink', { link = 'ThemeNormal' })
    vim.api.nvim_set_hl(0, 'Normal', { link = 'ThemeNormalLink' })
    vim.api.nvim_exec_autocmds('ColorScheme', {})
  ]])
  expect.equality(file_colors(), { fg = 0x123456, bg = 0x654321 })
end

T["plain filename and position components remain unstyled in custom layouts"] = function()
  child.lua([[
    vim.api.nvim_buf_set_lines(0, 0, -1, false, {'one'})
    require('irodori').setup({
      statusline = {left = {'filename'}, right = {'position'}},
      tabline = false,
      winbar = false,
    })
  ]])
  contains(status(), "1:1")
  expect.equality(status_group("IrodoriFilename"), false)
  expect.equality(status_group("IrodoriCursor"), false)
end

T["literal text, native formats, contextual functions and empty sections"] = function()
  child.lua([[
    require('irodori').setup({
      statusline = {
        left = {{text = '100%'}},
        center = {function(ctx) return ctx.surface .. ':' .. ctx.buf end},
        right = {function() return nil end, {format = '%l:%c', hl = 'Comment'}},
        separator = '%',
      },
      winbar = {left = {{text = 'custom'}}},
      tabline = false,
      statuscolumn = {left = {function(ctx) return tostring(ctx.lnum) .. ' ' end}},
    })
    vim.wo.number = true
    vim.api.nvim_buf_set_lines(0, 0, -1, false, {'one', 'two'})
  ]])
  local text = status()
  contains(text, "100%")
  contains(text, "statusline:" .. child.api.nvim_get_current_buf())
  contains(text, "1:1")
  contains(line(1), "custom")
  expect.equality(line(2):match("^1%s+one") ~= nil, true)
  expect.equality(line(3):match("^2%s+two") ~= nil, true)
end

T["diagnostic cache follows changes and inactive windows use their own buffer"] = function()
  child.lua([[
    vim.cmd('file first.lua')
    require('irodori').setup({statusline = {laststatus = 2}})
    local ns = vim.api.nvim_create_namespace('test')
    vim.diagnostic.set(ns, 0, {{lnum = 0, col = 0, message = 'bad', severity = vim.diagnostic.severity.ERROR}})
    vim.g.first_win = vim.api.nvim_get_current_win()
    vim.cmd('vnew second.lua')
  ]])
  local first =
    child.lua_get([[vim.api.nvim_eval_statusline(vim.o.statusline, {winid = vim.g.first_win, maxwidth = 100}).str]])
  contains(first, "first.lua")
  contains(first, "E1")
  expect.equality(first:find("NORMAL", 1, true), nil)
  expect.equality(status():find("E1", 1, true), nil)
  child.lua([[vim.diagnostic.reset(vim.api.nvim_create_namespace('test'))]])
  first =
    child.lua_get([[vim.api.nvim_eval_statusline(vim.o.statusline, {winid = vim.g.first_win, maxwidth = 100}).str]])
  expect.equality(first:find("E1", 1, true), nil)
end

T["reconfiguration and disable restore options without taking local overrides"] = function()
  child.lua([[
    vim.go.statusline = 'old status'
    vim.go.winbar = 'old winbar'
    vim.go.statuscolumn = 'old column'
    vim.api.nvim_set_option_value('statuscolumn', 'local column', {scope = 'local', win = 0})
    vim.go.tabline = 'old tabs'
    vim.o.laststatus = 2
    vim.o.showtabline = 1
    require('irodori').setup()
    vim.wo.winbar = 'local winbar'
    require('irodori').setup({statusline = false, tabline = false})
  ]])
  expect.equality(child.lua_get("vim.go.statusline"), "old status")
  expect.equality(child.lua_get("vim.go.tabline"), "old tabs")
  expect.equality(child.lua_get("vim.o.laststatus"), 2)
  expect.equality(child.lua_get("vim.o.showtabline"), 1)
  expect.equality(child.lua_get("vim.wo.winbar"), "local winbar")
  child.lua([[require('irodori').disable()]])
  expect.equality(child.lua_get("vim.go.winbar"), "old winbar")
  expect.equality(child.lua_get("vim.wo.statuscolumn"), "local column")
  expect.equality(child.lua_get("vim.go.statuscolumn"), "old column")
end

return T
