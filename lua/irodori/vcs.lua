local api = vim.api
local M = {}
local state

local function git_integration(buf)
  local vars = vim.b[buf]
  local branch = vars.gitsigns_head
  if not branch or branch == "" then
    local summary = vars.minigit_summary
    branch = summary and summary.head_name
  end
  return branch ~= "" and branch or nil
end

local function discover(buf, refresh)
  local s = state
  if not api.nvim_buf_is_valid(buf) or vim.bo[buf].buftype ~= "" then
    return
  end
  local name = api.nvim_buf_get_name(buf)
  if name == "" then
    return
  end
  local root = s.buffers[buf]
  if root == nil or refresh then
    root = vim.fs.root(name, { ".jj", ".git" }) or false
    s.buffers[buf] = root
  end
  if not root then
    return
  end
  local repo = s.repos[root]
  if not repo or refresh then
    local kind = vim.uv.fs_stat(root .. "/.jj") and "jj" or "git"
    if not repo or repo.kind ~= kind then
      repo = { kind = kind }
      s.repos[root] = repo
    end
  end
  if repo.kind == "git" and git_integration(buf) then
    return
  end
  if s.executables[repo.kind] == nil then
    s.executables[repo.kind] = vim.fn.executable(repo.kind) == 1
  end
  if not s.executables[repo.kind] or repo.pending or (repo.checked and not refresh) then
    return
  end
  local command = repo.kind == "jj"
      and {
        "jj",
        "--ignore-working-copy",
        "log",
        "-r",
        "@",
        "--no-graph",
        "--color=never",
        "-T",
        'change_id.short(8) ++ if(bookmarks, " " ++ bookmarks.join(","))',
      }
    or { "git", "branch", "--show-current" }
  repo.pending = true
  local ok = pcall(
    vim.system,
    command,
    { cwd = root, text = true },
    vim.schedule_wrap(function(result)
      if state ~= s or s.repos[root] ~= repo then
        return
      end
      repo.pending = false
      repo.checked = true
      local label = result.code == 0 and vim.trim(result.stdout) or nil
      if label == "" then
        label = repo.kind == "git" and "HEAD" or nil
      end
      repo.label = label
      vim.cmd.redrawstatus()
    end)
  )
  if not ok then
    repo.pending = false
    repo.checked = true
  end
end

function M.get(ctx)
  if not state then
    return
  end
  local repo = state.repos[state.buffers[ctx.buf]]
  if not repo then
    return
  end
  if repo.kind == "jj" then
    if repo.label then
      return { text = state.jj_prefix .. repo.label, hl = state.hl }
    end
    return
  end
  local branch = git_integration(ctx.buf) or repo.label
  if branch then
    return { text = state.git_prefix ~= "" and state.git_prefix .. branch or branch, hl = state.hl }
  end
end

function M.start(group, config)
  config = config or {}
  local prefixes = config.prefixes or {}
  state = {
    buffers = {},
    repos = {},
    executables = {},
    git_prefix = prefixes.git or "",
    jj_prefix = prefixes.jj or "jj ",
    hl = config.hl or "Comment",
  }
  api.nvim_create_autocmd({ "BufEnter", "BufFilePost" }, {
    group = group,
    callback = function(event)
      if event.event == "BufFilePost" then
        state.buffers[event.buf] = nil
      end
      discover(event.buf, false)
    end,
  })
  api.nvim_create_autocmd({ "FocusGained", "BufWritePost" }, {
    group = group,
    callback = function(event)
      discover(event.buf, true)
    end,
  })
  api.nvim_create_autocmd("BufWipeout", {
    group = group,
    callback = function(event)
      state.buffers[event.buf] = nil
    end,
  })
  for _, win in ipairs(api.nvim_list_wins()) do
    discover(api.nvim_win_get_buf(win), false)
  end
end

function M.stop()
  state = nil
end

return M
