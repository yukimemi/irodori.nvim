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

local function floats()
  return child.lua_get([[(function()
    local result = {}
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      local config = vim.api.nvim_win_get_config(win)
      if config.relative == 'editor' then
        local lines = vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, -1, false)
        result[#result + 1] = {row = config.row, col = config.col, text = table.concat(lines, '\n'), height = config.height, width = config.width}
      end
    end
    table.sort(result, function(a,b) return a.row < b.row end)
    return result
  end)()]])
end

local function wait_for_count(count)
  expect.equality(
    vim.wait(2000, function()
      return #floats() == count
    end, 20),
    true
  )
end

T["notifications are opt-in and restore the previous handler"] = function()
  child.lua([[
    vim.g.original_notify = 0
    _G.previous_notify = function() vim.g.original_notify = vim.g.original_notify + 1 end
    vim.notify = _G.previous_notify
    require('irodori').setup()
    vim.notify('native')
  ]])
  expect.equality(child.lua_get("vim.g.original_notify"), 1)
  child.lua([[require('irodori').setup({notifications = true}); vim.notify('toast')]])
  wait_for_count(1)
  child.lua([[require('irodori').disable(); vim.notify('native')]])
  expect.equality(floats(), {})
  expect.equality(child.lua_get("vim.g.original_notify"), 2)
  child.lua(
    [[require('irodori').setup({notifications = true}); vim.notify = function() end; require('irodori').disable()]]
  )
  expect.equality(child.lua_get("vim.notify == _G.previous_notify"), false)
end

T["stack, custom formatting, icons, bounded history and dismissal"] = function()
  child.lua([[
    require('irodori').setup({notifications = {
      timeout = 0, max_visible = 2, history_limit = 3,
      icons = {[vim.log.levels.ERROR] = '!'},
      format = function(entry)
        if entry.message ~= 'skip' then return 'Body: ' .. entry.message end
      end,
    }})
    vim.notify('first')
    vim.notify('second')
    vim.notify('skip')
    vim.notify('third', vim.log.levels.ERROR, {title = 'Example'})
  ]])
  wait_for_count(2)
  local windows = floats()
  expect.equality(windows[1].text, "Body: third")
  expect.equality(windows[2].text, "Body: second")
  local screen = child.get_screenshot()
  local text = table.concat(vim.tbl_map(table.concat, screen.text), "\n")
  expect.equality(text:find("! Example", 1, true) ~= nil, true)
  expect.equality(
    child.lua_get([[vim.tbl_map(function(e) return e.message end, require('irodori.notify').history())]]),
    { "second", "skip", "third" }
  )
  child.lua([[require('irodori.notify').dismiss()]])
  expect.equality(floats(), {})
  expect.equality(child.lua_get([[#require('irodori.notify').history()]]), 3)
end

T["the history command shows full messages after dismissal"] = function()
  child.lua([[
    require('irodori').setup({notifications = {timeout = 0, max_height = 1, history_limit = 2}})
    vim.notify('discarded')
    vim.notify('older')
    vim.notify('first line\n日本語', vim.log.levels.ERROR, {title = 'Newest'})
  ]])
  wait_for_count(3)
  child.lua([[require('irodori.notify').dismiss()]])
  child.cmd("IrodoriNotifications")
  local screen = child.get_screenshot()
  local text = table.concat(vim.tbl_map(table.concat, screen.text), "\n")
  local newest = assert(text:find("Newest", 1, true))
  local older = assert(text:find("older", 1, true))
  expect.equality(newest < older, true)
  expect.equality(text:find("discarded", 1, true), nil)
  expect.equality(child.lua_get("vim.api.nvim_buf_get_lines(0, 1, 3, false)"), { "first line", "日本語" })
  expect.equality(child.lua_get("vim.bo.modifiable"), false)
  child.type_keys("q")
  expect.equality(child.lua_get("#vim.api.nvim_tabpage_list_wins(0)"), 1)
end

T["the history command is available only while notifications are enabled"] = function()
  child.lua([[require('irodori').setup()]])
  expect.equality(child.lua_get("vim.fn.exists(':IrodoriNotifications')"), 0)
  child.lua([[require('irodori').setup({notifications = true}); vim.notify('old session')]])
  wait_for_count(1)
  child.lua([[require('irodori').setup({notifications = true})]])
  child.cmd("IrodoriNotifications")
  expect.equality(child.lua_get("vim.api.nvim_get_current_line()"), "No notifications in this session.")
  child.type_keys("q")
  child.lua([[require('irodori').disable()]])
  expect.equality(child.lua_get("vim.fn.exists(':IrodoriNotifications')"), 0)
end

T["disabling restores the editor after the history command is deleted"] = function()
  child.lua([[
    vim.go.statusline = 'previous statusline'
    vim.notify = function(message) vim.g.previous_message = message end
    require('irodori').setup({notifications = {timeout = 0}})
    vim.notify('toast')
  ]])
  wait_for_count(1)
  child.cmd("delcommand IrodoriNotifications")
  child.lua([[require('irodori').disable(); vim.notify('restored handler')]])
  expect.equality(floats(), {})
  expect.equality(child.lua_get("vim.g.previous_message"), "restored handler")
  expect.equality(child.lua_get("vim.go.statusline"), "previous statusline")
end

T["an existing global history command survives enabling and disabling notifications"] = function()
  child.lua([[
    vim.g.command_calls = 0
    vim.api.nvim_create_user_command('IrodoriNotifications', function()
      vim.g.command_calls = vim.g.command_calls + 1
    end, {})
    require('irodori').setup({notifications = {timeout = 0}})
    vim.notify('toast')
  ]])
  wait_for_count(1)
  child.cmd("IrodoriNotifications")
  expect.equality(child.lua_get("vim.g.command_calls"), 1)
  child.lua([[require('irodori').disable()]])
  child.cmd("IrodoriNotifications")
  expect.equality(child.lua_get("vim.g.command_calls"), 2)
end

T["a replacement history command survives disabling notifications"] = function()
  child.lua([[
    vim.g.command_calls = 0
    require('irodori').setup({notifications = true})
    vim.api.nvim_create_user_command('IrodoriNotifications', function()
      vim.g.command_calls = vim.g.command_calls + 1
    end, {desc = 'Show Irodori notification history'})
  ]])
  child.cmd("IrodoriNotifications")
  expect.equality(child.lua_get("vim.g.command_calls"), 1)
  child.lua([[require('irodori').disable()]])
  child.cmd("IrodoriNotifications")
  expect.equality(child.lua_get("vim.g.command_calls"), 2)
end

T["timeouts, wrapped text, corner positioning and tab switch"] = function()
  child.lua([[
    require('irodori').setup({notifications = {position = 'bottom-left', timeout = 0, max_width = 12, max_height = 3}})
    vim.notify(string.rep('日本語', 20), vim.log.levels.INFO)
    vim.notify('temporary', vim.log.levels.INFO, {timeout = 100})
  ]])
  wait_for_count(1)
  local window = floats()[1]
  expect.equality(window.width, 12)
  expect.equality(window.height, 3)
  expect.equality(window.col, 1)
  child.cmd("tabnew")
  wait_for_count(1)
  expect.equality(floats()[1].text, string.rep("日本語", 20))
  child.lua([[require('irodori').setup({notifications = false})]])
  expect.equality(floats(), {})
end

T["fast-event notifications and display resizing keep windows within the editor"] = function()
  child.lua([[
    require('irodori').setup({notifications = {timeout = 0, max_width = 60}})
    local timer = vim.uv.new_timer()
    timer:start(0, 0, function()
      vim.notify(string.rep('a', 70))
      timer:close()
    end)
    vim.notify('first')
  ]])
  wait_for_count(2)
  child.lua([[
    vim.o.columns = 30
    vim.o.lines = 8
    vim.api.nvim_exec_autocmds('VimResized', {})
  ]])
  wait_for_count(1)
  local window = floats()[1]
  expect.equality(window.text, string.rep("a", 70))
  expect.equality(window.col + window.width + 2 <= 30, true)
  child.lua([[
    vim.o.columns = 100
    vim.o.lines = 24
    vim.api.nvim_exec_autocmds('VimResized', {})
  ]])
  wait_for_count(2)
  expect.equality(floats()[2].text, "first")
end

T["notification buffers do not fire BufNew"] = function()
  child.lua([[
    require('irodori').setup({notifications = {timeout = 0}})
    vim.o.eventignore = 'BufEnter'
    vim.g.buf_new_count = 0
    vim.api.nvim_create_autocmd('BufNew', {
      callback = function()
        vim.g.buf_new_count = vim.g.buf_new_count + 1
        if vim.g.buf_new_count < 8 then vim.notify('buffer created') end
      end,
    })
    vim.notify('original')
  ]])
  wait_for_count(1)
  expect.equality(child.lua_get("vim.g.buf_new_count"), 0)
  expect.equality(child.lua_get("vim.o.eventignore"), "BufEnter")
  expect.equality(floats()[1].text, "original")
  child.lua([[vim.api.nvim_create_buf(true, false)]])
  wait_for_count(2)
  expect.equality(child.lua_get("vim.g.buf_new_count"), 1)
  expect.equality(floats()[1].text, "buffer created")
  expect.equality(child.lua_get([[#require('irodori.notify').history()]]), 2)
end

T["notification options do not fire OptionSet"] = function()
  child.lua([[
    require('irodori').setup({notifications = {timeout = 0}})
    vim.g.option_set_count = 0
    vim.api.nvim_create_autocmd('OptionSet', {
      callback = function()
        vim.g.option_set_count = vim.g.option_set_count + 1
        if vim.g.option_set_count < 8 then vim.notify('option changed') end
      end,
    })
    vim.notify('original')
  ]])
  wait_for_count(1)
  expect.equality(child.lua_get("vim.g.option_set_count"), 0)
  expect.equality(floats()[1].text, "original")
  child.lua([[vim.o.eventignore = 'BufEnter']])
  wait_for_count(2)
  expect.equality(child.lua_get("vim.g.option_set_count"), 1)
  expect.equality(child.lua_get("vim.o.eventignore"), "BufEnter")
  expect.equality(floats()[1].text, "option changed")
  expect.equality(child.lua_get([[#require('irodori.notify').history()]]), 2)
end

T["expiration does not fire WinClosed or BufWipeout"] = function()
  child.lua([[
    require('irodori').setup({notifications = {timeout = 10}})
    vim.g.closed_count = 0
    vim.g.wiped_count = 0
    vim.api.nvim_create_autocmd('WinClosed', {
      callback = function()
        vim.g.closed_count = vim.g.closed_count + 1
        if vim.g.closed_count < 8 then vim.notify('window closed') end
      end,
    })
    vim.api.nvim_create_autocmd('BufWipeout', {
      callback = function()
        vim.g.wiped_count = vim.g.wiped_count + 1
        if vim.g.wiped_count < 8 then vim.notify('buffer wiped') end
      end,
    })
    vim.notify('original')
  ]])
  expect.equality(
    child.lua_get([[vim.wait(2000, function()
      return #require('irodori.notify').history() >= 1 and #vim.api.nvim_list_wins() == 1
    end)]]),
    true
  )
  expect.equality(child.lua_get("vim.g.closed_count"), 0)
  expect.equality(child.lua_get("vim.g.wiped_count"), 0)
  expect.equality(child.lua_get([[#require('irodori.notify').history()]]), 1)
  child.lua([[vim.cmd.vsplit(); vim.cmd.close()]])
  expect.equality(child.lua_get("vim.g.closed_count"), 1)
  child.lua([[vim.api.nvim_buf_delete(vim.api.nvim_create_buf(false, true), {force = true})]])
  expect.equality(child.lua_get("vim.g.wiped_count"), 1)
  expect.equality(
    child.lua_get([[vim.wait(2000, function()
      return #require('irodori.notify').history() >= 3 and #vim.api.nvim_list_wins() == 1
    end)]]),
    true
  )
  expect.equality(child.lua_get("vim.g.closed_count"), 1)
  expect.equality(child.lua_get("vim.g.wiped_count"), 1)
  expect.equality(child.lua_get([[#require('irodori.notify').history()]]), 3)
end

T["formatter failures fall back to the original message"] = function()
  child.lua([[
    require('irodori').setup({notifications = {
      timeout = 0,
      format = function(entry)
        if entry.message == 'error' then error('formatter failed') end
        return {}
      end,
    }})
    vim.notify('error', vim.log.levels.ERROR, {title = 'Original title'})
    vim.notify('invalid return')
  ]])
  wait_for_count(2)
  expect.equality(floats()[1].text, "invalid return")
  expect.equality(floats()[2].text, "error")
  expect.equality(
    child.lua_get([[vim.tbl_map(function(e) return e.message end, require('irodori.notify').history())]]),
    { "error", "invalid return" }
  )
  local screen = child.get_screenshot()
  local text = table.concat(vim.tbl_map(table.concat, screen.text), "\n")
  expect.equality(text:find("Original title", 1, true) ~= nil, true)
end

return T
