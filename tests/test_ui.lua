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
