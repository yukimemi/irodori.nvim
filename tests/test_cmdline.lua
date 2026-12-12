local child = MiniTest.new_child_neovim()
local expect = MiniTest.expect
local ui
local special_seen
local command_row

local function ui_request(method, args)
  ui:write(vim.mpack.encode({ 0, 1, method, args }))
end

local T = MiniTest.new_set({
  hooks = {
    pre_case = function()
      child.restart({ "-u", "NONE" })
      child.lua([[vim.opt.rtp:prepend(vim.fn.getcwd())]])
      -- Use a separate raw RPC connection for the UI so redraw notifications
      -- are not received by the test runner's Neovim RPC server.
      ui = assert(vim.uv.new_pipe(false))
      local connected
      ui:connect(child.job.address, function(err)
        connected = err or true
      end)
      expect.equality(
        vim.wait(2000, function()
          return connected ~= nil
        end, 10),
        true
      )
      expect.equality(connected, true)
      special_seen = false
      command_row = {}
      local decode = vim.mpack.Unpacker()
      ui:read_start(function(_, data)
        if not data then
          return
        end
        local pos = 1
        while pos <= #data do
          local message
          message, pos = decode(data, pos)
          if message and message[1] == 2 and message[2] == "redraw" then
            for _, event in ipairs(message[3]) do
              if event[1] == "grid_line" then
                for i = 2, #event do
                  local grid, row, col, cells = unpack(event[i])
                  for _, cell in ipairs(cells) do
                    if cell[1] == "^" then
                      special_seen = true
                    end
                    if grid == 1 and row == 23 then
                      for _ = 1, cell[3] or 1 do
                        col = col + 1
                        command_row[col] = cell[1]
                      end
                    end
                  end
                end
              end
            end
          end
        end
      end)
      ui_request("nvim_ui_attach", { 100, 24, { rgb = true, ext_linegrid = true } })
      expect.equality(
        vim.wait(2000, function()
          return #child.api.nvim_list_uis() == 1
        end, 10),
        true
      )
    end,
    post_case = function()
      if ui and not ui:is_closing() then
        ui:close()
      end
      ui = nil
      child.stop()
    end,
  },
})

local function floats()
  return child.api.nvim_exec_lua(
    [[
    local result = {}
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      local cfg = vim.api.nvim_win_get_config(win)
      if cfg.relative == 'editor' then
        local buf = vim.api.nvim_win_get_buf(win)
        result[#result + 1] = {
          buf = buf,
          text = table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), '\n'),
          cursor = vim.api.nvim_win_get_cursor(win), row = cfg.row, col = cfg.col,
          width = cfg.width, height = cfg.height,
        }
      end
    end
    return result
  ]],
    {}
  )
end

local function wait_for(predicate)
  expect.equality(vim.wait(2000, predicate, 15), true)
end

local function contains(text, fragment)
  expect.equality(text:find(fragment, 1, true) ~= nil, true)
end

local function prompt(text)
  local float
  wait_for(function()
    float = floats()[1]
    return float and float.text:find(text, 1, true) ~= nil
  end)
  return float
end

local function closed()
  wait_for(function()
    return #floats() == 0
  end)
end

local function screen()
  local lines = child.api.nvim_exec_lua(
    [[
    local lines = {}
    for row = 1, vim.o.lines do
      local cells = {}
      for col = 1, vim.o.columns do
        cells[col] = vim.fn.screenstring(row, col)
      end
      lines[row] = table.concat(cells)
    end
    return lines
  ]],
    {}
  )
  return table.concat(lines, "\n")
end

T["cmdline is opt-in, executes native commands and restores presentation"] = function()
  child.lua([[require('irodori').setup()]])
  child.type_keys(":let g:palette_test = 1")
  closed()
  contains(screen(), ":let g:palette_test = 1")
  child.type_keys("<Esc>")
  child.lua([[require('irodori').setup({cmdline = { icons = {[':'] = '>'}, titles = {[':'] = 'Palette'} }})]])
  local win = child.api.nvim_get_current_win()
  child.type_keys(":let g:palette_test = 31")
  local float = prompt(":let g:palette_test = 31")
  expect.equality(float.cursor, { 1, #float.text - 1 })
  expect.equality(child.api.nvim_get_current_win(), win)
  wait_for(function()
    return screen():find("> Palette", 1, true) ~= nil
  end)
  child.type_keys("<CR>")
  closed()
  expect.equality(child.lua_get("vim.g.palette_test"), 31)
  child.lua([[require('irodori').setup({cmdline = {enabled = false}})]])
  child.type_keys(":echo 42")
  closed()
  contains(screen(), ":echo 42")
  child.type_keys("<Esc>")
end

T["search uses native incremental search and distinguishes direction"] = function()
  child.lua([[
    vim.api.nvim_buf_set_lines(0, 0, -1, false, {'begin', 'target', 'middle', 'target'})
    require('irodori').setup({cmdline = {icons = {['/'] = 'F', ['?'] = 'B'}}})
  ]])
  child.type_keys("/target")
  prompt("/target")
  wait_for(function()
    return screen():find("F Search", 1, true) ~= nil
  end)
  child.type_keys("<CR>")
  closed()
  expect.equality(child.api.nvim_win_get_cursor(0), { 2, 0 })
  child.type_keys("?begin")
  prompt("?begin")
  wait_for(function()
    return screen():find("B Search backward", 1, true) ~= nil
  end)
  child.type_keys("<CR>")
  closed()
  expect.equality(child.api.nvim_win_get_cursor(0), { 1, 0 })
end

T["Unicode editing and nested expression prompts keep the native cursor and text"] = function()
  child.lua([[require('irodori').setup({cmdline = true})]])
  child.type_keys(":let g:palette_test = '日語'")
  local float = prompt("日語")
  child.type_keys("<Left>", "<Left>")
  wait_for(function()
    return floats()[1].cursor[2] == float.cursor[2] - #"語'"
  end)
  child.type_keys("本", "<CR>")
  closed()
  expect.equality(child.lua_get("vim.g.palette_test"), "日本語")
  child.type_keys(":let g:answer = ", "<C-R>=6*7")
  prompt("=6*7")
  child.type_keys("<CR>")
  prompt("let g:answer = 42")
  child.type_keys("<CR>")
  closed()
  expect.equality(child.lua_get("vim.g.answer"), 42)
end

for _, mode in ipairs({ "split", "nosplit" }) do
  T["substitution preview keeps the current command visible with inccommand=" .. mode] = function()
    child.lua(
      [[
      vim.o.inccommand = ...
      vim.api.nvim_buf_set_lines(0, 0, -1, false, {'before aaa after'})
      require('irodori').setup({cmdline = true})
    ]],
      { mode }
    )
    child.type_keys(":%s/aaa/ZZZ/g")
    local function preview_visible(command)
      wait_for(function()
        local text = screen()
        return text:find(command, 1, true) ~= nil and text:find("before ZZZ after", 1, true) ~= nil
      end)
    end
    preview_visible(":%s/aaa/ZZZ/g")
    child.type_keys("e")
    preview_visible(":%s/aaa/ZZZ/ge")
    child.type_keys("<Esc>")
    closed()
    expect.equality(child.api.nvim_get_current_line(), "before aaa after")
  end
end

local locked_prompt_invocations = {
  {
    "mapping",
    function()
      ui_request("nvim_input", { "Q" })
    end,
  },
  {
    "typed :noautocmd",
    function()
      child.type_keys(":noautocmd normal Q")
      prompt(":noautocmd normal Q")
      ui_request("nvim_input", { "<CR>" })
    end,
  },
  {
    "scripted :noautocmd",
    function()
      child.lua_notify([[vim.cmd('noautocmd normal Q')]])
    end,
  },
  {
    "ignored CmdlineLeave",
    function()
      child.lua([[vim.o.eventignore = 'CmdlineLeave']])
      ui_request("nvim_input", { "Q" })
    end,
  },
}

for _, invocation in ipairs(locked_prompt_invocations) do
  local name, open_prompt = unpack(invocation)
  T["expression mappings display the native input prompt before submission: " .. name] = function()
    child.lua([[
      require('irodori').setup({cmdline = true})
      vim.keymap.set('n', 'Q', function()
        vim.g.answer = vim.fn.input('Input: ')
        return ''
      end, {expr = true})
    ]])
    open_prompt()
    local shown = vim.wait(2000, function()
      return table.concat(command_row):find("Input: ", 1, true) ~= nil
    end, 15)
    ui_request("nvim_input", { "hello" })
    local typed = vim.wait(2000, function()
      return table.concat(command_row):find("Input: hello", 1, true) ~= nil
    end, 15)
    ui_request("nvim_input", { "<CR>" })
    expect.equality(shown, true)
    expect.equality(typed, true)
    wait_for(function()
      return not child.is_blocked() and child.lua_get("vim.g.answer") == "hello"
    end)
    closed()
    child.type_keys(":echo 1")
    prompt(":echo 1")
    child.type_keys("<Esc>")
    closed()
  end
end

T["a nested locked prompt is visible and restores the outer palette without lifecycle events"] = function()
  child.lua([[
    require('irodori').setup({cmdline = true})
    vim.o.eventignore = 'CmdlineEnter,CmdlineLeave'
    vim.keymap.set('c', '<F5>', function()
      return vim.fn.input('Nested: ')
    end, {expr = true})
  ]])
  child.type_keys(":let g:answer = ")
  prompt("let g:answer = ")
  ui_request("nvim_input", { "<F5>" })
  local shown = vim.wait(2000, function()
    return table.concat(command_row):find("Nested: ", 1, true) ~= nil
  end, 15)
  ui_request("nvim_input", { "123" })
  local typed = vim.wait(2000, function()
    return table.concat(command_row):find("Nested: 123", 1, true) ~= nil
  end, 15)
  ui_request("nvim_input", { "<CR>" })
  expect.equality(shown, true)
  expect.equality(typed, true)
  prompt("let g:answer = 123")
  child.type_keys("<CR>")
  closed()
  expect.equality(child.lua_get("vim.g.answer"), 123)
end

T["input prompts preserve line breaks and secret input stays masked"] = function()
  child.lua([[require('irodori').setup({cmdline = true})]])
  child.lua_notify([[vim.g.answer = vim.fn.input({prompt = 'First line\nName: '})]])
  prompt("First line\nName: ")
  child.type_keys("Alice")
  prompt("Name: Alice")
  child.type_keys("<CR>")
  closed()
  expect.equality(child.lua_get("vim.g.answer"), "Alice")
  child.lua_notify([[vim.g.answer = vim.fn.inputsecret('Password: ')]])
  prompt("Password: ")
  child.type_keys("demo")
  local float = prompt("Password: ****")
  expect.equality(float.text:find("demo", 1, true), nil)
  child.type_keys("<CR>")
  closed()
  expect.equality(child.lua_get("vim.g.answer"), "demo")
end

T["multiline commands render context"] = function()
  child.lua([[require('irodori').setup({cmdline = true})]])
  child.api.nvim_input(":function! IrodoriPaletteTest()<CR>")
  child.api.nvim_input("return 42")
  local float = prompt("return 42")
  contains(float.text, "function! IrodoriPaletteTest()")
  child.api.nvim_input("<CR>endfunction<CR>")
  closed()
  expect.equality(child.lua_get("vim.fn.IrodoriPaletteTest()"), 42)
end

T["command-line window closes a visible palette without disabling it"] = function()
  child.lua([[require('irodori').setup({cmdline = true})]])
  child.type_keys(":let g:palette_test = 42")
  local float = prompt(":let g:palette_test = 42")
  child.api.nvim_input("<C-F>")
  wait_for(function()
    return child.api.nvim_eval("getcmdwintype()") == ":"
  end)
  closed()
  expect.equality(child.api.nvim_buf_is_valid(float.buf), false)
  expect.equality(child.api.nvim_get_current_line(), "let g:palette_test = 42")
  child.api.nvim_input("<CR>")
  wait_for(function()
    return child.api.nvim_eval("getcmdwintype()") == "" and child.lua_get("vim.g.palette_test") == 42
  end)
  child.type_keys(":echo 1")
  prompt(":echo 1")
  child.type_keys("<Esc>")
  closed()
end

T["wrapped command stays readable when the cursor moves and the editor resizes"] = function()
  child.lua([[require('irodori').setup({cmdline = {width = 18, max_height = 2, row = 0.5}})]])
  child.type_keys(":echo '" .. string.rep("1234567890", 6) .. "TAIL'")
  local float = prompt("TAIL'")
  expect.equality(float.height, 2)
  expect.equality(float.width, 18)
  wait_for(function()
    return screen():find("TAIL", 1, true) ~= nil
  end)
  child.type_keys("<Home>")
  wait_for(function()
    return screen():find(":echo", 1, true) ~= nil and floats()[1].cursor[2] == 2
  end)
  ui_request("nvim_ui_try_resize", { 14, 8 })
  wait_for(function()
    local win = floats()[1]
    return win.width == 12 and win.col + win.width + 2 <= 14 and win.row + win.height + 2 <= 8
  end)
  child.type_keys("<Esc>")
  closed()
end

T["completion integrations can follow the prompt and recover their previous anchor"] = function()
  child.lua([[
    vim.g.ui_cmdline_pos = {24, 0}
    require('irodori').setup({cmdline = {width = 24, row = 0.5}})
  ]])
  child.lua_notify([[vim.fn.input({prompt = 'First line\n値: '})]])
  local float = prompt("値: ")
  expect.equality(child.lua_get("vim.g.ui_cmdline_pos"), { float.row + 3, float.col + 4 })
  ui_request("nvim_ui_try_resize", { 40, 16 })
  wait_for(function()
    local resized = floats()[1]
    return resized.col ~= float.col
      and vim.deep_equal(child.lua_get("vim.g.ui_cmdline_pos"), { resized.row + 3, resized.col + 4 })
  end)
  child.type_keys("<Esc>")
  closed()
  expect.equality(child.lua_get("vim.g.ui_cmdline_pos"), { 24, 0 })
end

T["a locked completion anchor does not interrupt rendering and can be published after unlock"] = function()
  child.lua([[
    vim.g.ui_cmdline_pos = {24, 0}
    vim.cmd('lockvar g:ui_cmdline_pos')
    require('irodori').setup({cmdline = true})
  ]])
  child.type_keys(":echo 1")
  prompt(":echo 1")
  expect.equality(child.lua_get("vim.g.ui_cmdline_pos"), { 24, 0 })

  child.cmd("unlockvar g:ui_cmdline_pos")
  child.type_keys("<BS>", "2")
  local float = prompt(":echo 2")
  expect.equality(child.lua_get("vim.g.ui_cmdline_pos"), { float.row + 2, float.col + 2 })
  child.type_keys("<Esc>")
  closed()
  expect.equality(child.lua_get("vim.g.ui_cmdline_pos"), { 24, 0 })
end

T["disabling closes the prompt and wipes its buffer even with a locked completion anchor"] = function()
  child.lua([[require('irodori').setup({cmdline = true})]])
  child.type_keys(":echo 1")
  local float = prompt(":echo 1")
  local anchor = { float.row + 2, float.col + 2 }
  expect.equality(child.lua_get("vim.g.ui_cmdline_pos"), anchor)

  child.cmd("lockvar g:ui_cmdline_pos")
  child.lua([[require('irodori').disable()]])
  closed()
  expect.equality(child.api.nvim_buf_is_valid(float.buf), false)
  expect.equality(child.lua_get("vim.g.ui_cmdline_pos"), anchor)
  child.cmd("unlockvar g:ui_cmdline_pos")
  child.type_keys("<Esc>")
end

T["native completion works and reconfiguration leaves no stale windows"] = function()
  child.lua([[
    vim.o.wildmode = 'full'
    vim.o.wildoptions = 'pum'
    vim.api.nvim_create_user_command('PaletteAlpha', function() vim.g.selected = 'alpha' end, {})
    vim.api.nvim_create_user_command('PaletteBeta', function() vim.g.selected = 'beta' end, {})
    require('irodori').setup({cmdline = true})
  ]])
  child.type_keys(":Palette", "<Tab>")
  prompt("PaletteAlpha")
  wait_for(function()
    return screen():find("PaletteBeta", 1, true) ~= nil
  end)
  child.type_keys("<Tab>")
  prompt("PaletteBeta")
  child.type_keys("<CR>")
  closed()
  expect.equality(child.lua_get("vim.g.selected"), "beta")
  child.type_keys(":echo 3")
  local float = prompt(":echo 3")
  expect.equality(child.lua_get("vim.g.ui_cmdline_pos"), { float.row + 2, float.col + 2 })
  child.lua([[require('irodori').disable()]])
  closed()
  expect.equality(child.lua_get("vim.g.ui_cmdline_pos == nil"), true)
  child.type_keys("<Esc>")
  child.type_keys(":echo 4")
  closed()
  contains(screen(), ":echo 4")
  child.type_keys("<Esc>")
end

T["cmdline floats do not trigger notification-producing autocmds"] = function()
  child.lua([[
    require('irodori').setup({cmdline = true, notifications = {timeout = 0}})
    vim.api.nvim_create_autocmd({'BufNew', 'WinClosed', 'OptionSet', 'BufWipeout'}, {
      callback = function() vim.notify('unwanted event') end,
    })
  ]])
  child.type_keys(":echo 1")
  prompt("echo 1")
  child.type_keys("<Esc>")
  closed()
  expect.equality(child.lua_get([[#require('irodori.notify').history()]]), 0)
end

T["setup before a UI attaches enables the palette when a UI becomes available"] = function()
  ui_request("nvim_ui_detach", {})
  wait_for(function()
    return #child.api.nvim_list_uis() == 0
  end)
  child.lua([[require('irodori').setup({cmdline = true})]])
  ui_request("nvim_ui_attach", { 100, 24, { rgb = true, ext_linegrid = true } })
  wait_for(function()
    return #child.api.nvim_list_uis() == 1
  end)
  child.type_keys(":echo 1")
  prompt("echo 1")
  child.type_keys("<Esc>")
  closed()
end

T["literal key insertion displays the pending special character"] = function()
  child.lua([[require('irodori').setup({cmdline = true})]])
  child.api.nvim_input(":echo 'a")
  prompt(":echo 'a")
  special_seen = false
  child.api.nvim_input("<C-V>")
  local drawn = vim.wait(2000, function()
    return special_seen
  end, 10)
  child.api.nvim_input("<Tab>")
  prompt(":echo 'a^I")
  expect.equality(drawn, true)
  child.api.nvim_input("<Esc>")
  closed()
end

T["external command-line GUIs keep their own presentation"] = function()
  ui_request("nvim_ui_detach", {})
  wait_for(function()
    return #child.api.nvim_list_uis() == 0
  end)
  ui_request("nvim_ui_attach", { 100, 24, { rgb = true, ext_linegrid = true, ext_cmdline = true } })
  wait_for(function()
    return #child.api.nvim_list_uis() == 1
  end)
  child.lua([[require('irodori').setup({cmdline = true})]])
  child.type_keys(":let g:palette_test = 42")
  wait_for(function()
    return child.lua_get("vim.fn.getcmdline()") == "let g:palette_test = 42"
  end)
  closed()
  child.type_keys("<CR>")
  expect.equality(child.lua_get("vim.g.palette_test"), 42)
end

return T
