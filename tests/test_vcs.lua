local child = MiniTest.new_child_neovim()
local expect = MiniTest.expect
local dir
local T = MiniTest.new_set({
  hooks = {
    pre_case = function()
      dir = vim.fn.tempname()
      vim.fn.mkdir(dir, "p")
      child.restart({ "-u", "NONE" })
      child.lua([[vim.opt.rtp:prepend(vim.fn.getcwd())]])
    end,
    post_case = function()
      child.stop()
      vim.fn.delete(dir, "rf")
    end,
  },
})

local function run(command)
  local result = vim.system(command, { cwd = dir, text = true }):wait()
  assert(result.code == 0, result.stderr)
  return vim.trim(result.stdout)
end

local function open()
  child.cmd("edit " .. vim.fn.fnameescape(dir .. "/sample.lua"))
  child.lua([[require('irodori').setup()]])
end

local function wait_for(fragment)
  expect.equality(
    vim.wait(5000, function()
      local status = child.lua_get([[vim.api.nvim_eval_statusline(vim.o.statusline, {maxwidth = 120}).str]])
      return status:find(fragment, 1, true) ~= nil
    end, 50),
    true
  )
end

T["Git branch is queried asynchronously and refreshed on focus"] = function()
  if vim.fn.executable("git") ~= 1 then
    MiniTest.skip("git is unavailable")
  end
  run({ "git", "init", "-b", "test-branch" })
  open()
  wait_for("test-branch")
  run({ "git", "-c", "user.name=Test", "-c", "user.email=test@example.com", "commit", "--allow-empty", "-m", "initial" })
  run({ "git", "switch", "-c", "next-branch" })
  child.api.nvim_exec_autocmds("FocusGained", {})
  wait_for("next-branch")
  run({ "git", "switch", "--detach" })
  child.api.nvim_exec_autocmds("FocusGained", {})
  wait_for("HEAD")
end

T["custom Git prefix and highlight decorate only a real branch"] = function()
  if vim.fn.executable("git") ~= 1 then
    MiniTest.skip("git is unavailable")
  end
  run({ "git", "init", "-b", "test-branch" })
  open()
  child.lua([[
    vim.api.nvim_set_hl(0, 'IrodoriTestBranch', {fg = '#00ffff'})
    require('irodori').setup({
      components = {vcs = {prefixes = {git = 'GIT% '}, hl = 'IrodoriTestBranch'}},
    })
  ]])
  wait_for("GIT% test-branch")
  expect.equality(
    child.lua_get([[(function()
      local result = vim.api.nvim_eval_statusline(vim.o.statusline, {maxwidth = 120, highlights = true})
      for _, hl in ipairs(result.highlights) do
        if hl.group == 'IrodoriTestBranch' or vim.tbl_contains(hl.groups or {}, 'IrodoriTestBranch') then
          return true
        end
      end
      return false
    end)()]]),
    true
  )
  child.lua([[vim.b.gitsigns_head = 'integration%branch']])
  wait_for("GIT% integration%branch")
  child.cmd("enew")
  local status = child.lua_get([[vim.api.nvim_eval_statusline(vim.o.statusline, {maxwidth = 120}).str]])
  expect.equality(status:find("GIT%", 1, true), nil)
  child.cmd("buffer #")
  child.lua([[require('irodori').setup()]])
  wait_for("integration%branch")
  status = child.lua_get([[vim.api.nvim_eval_statusline(vim.o.statusline, {maxwidth = 120}).str]])
  expect.equality(status:find("GIT%", 1, true), nil)
end

T["colocated jj takes precedence and refreshes change ID"] = function()
  if vim.fn.executable("jj") ~= 1 then
    MiniTest.skip("jj is unavailable")
  end
  run({ "jj", "git", "init", "--colocate" })
  local function id()
    return run({
      "jj",
      "--ignore-working-copy",
      "log",
      "-r",
      "@",
      "--no-graph",
      "--color=never",
      "-T",
      "change_id.short(8)",
    })
  end
  open()
  child.lua([[vim.b.gitsigns_head = 'not-jj']])
  wait_for("jj " .. id())
  run({ "jj", "--config", 'user.name="Test"', "--config", 'user.email="test@example.com"', "new" })
  child.api.nvim_exec_autocmds("FocusGained", {})
  wait_for("jj " .. id())
  child.lua([[require('irodori').setup({components = {vcs = {prefixes = {jj = 'JJ% '}}}})]])
  wait_for("JJ% " .. id())
end

return T
