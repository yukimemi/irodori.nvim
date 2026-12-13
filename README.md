<p align="center"><img src="assets/logo.svg" alt="irodori.nvim — Color your Neovim." width="400"></p>

# irodori.nvim

[![CI](https://github.com/yukimemi/irodori.nvim/actions/workflows/ci.yml/badge.svg)](https://github.com/yukimemi/irodori.nvim/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](https://github.com/yukimemi/irodori.nvim/blob/main/LICENSE)
[![Neovim 0.11+](https://img.shields.io/badge/Neovim-0.11+-57A143?logo=neovim&logoColor=white)](https://neovim.io)

A small, fast, configurable UI plugin for Neovim. Good defaults, ordinary Lua functions,
and native rendering. No runtime dependencies. Requires Neovim 0.11 or newer.

## Install

With [rvpm](https://github.com/yukimemi/rvpm):

```sh
rvpm add yukimemi/irodori.nvim --no-lazy --no-ai --setup '{}'
```

Or in `config.toml`:

```toml
[[plugins]]
url = "https://github.com/yukimemi/irodori.nvim"
setup = {}
```

rvpm detects the `irodori` module and calls `setup()` with the defaults. Don't call it again in a hook.

Or with [lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{ "yukimemi/irodori.nvim", opts = {} }
```

## Showcase

Pick an example below and paste its Lua configuration into your Neovim config
after irodori is on the runtime path. To combine examples, merge their options
into a single `setup()` call. The Powerline, command-line, and notification
examples use a [Nerd Font](https://www.nerdfonts.com/) for their icons.

The screenshots use Neovim's built-in `default` colorscheme. The layout
examples use two splits with sample diagnostics. To match the colors and editor
options, apply these shared settings before the example configuration:

<details>
<summary>Shared editor settings</summary>

```lua
vim.o.background = "dark"
vim.o.termguicolors = true
vim.cmd.colorscheme("default")
vim.o.number = true
vim.o.signcolumn = "yes"
vim.o.showmode = false
vim.o.ruler = false
```

</details>

### Default

One global statusline with mode, filename, and cursor-position color blocks.
The active buffer tab uses an accent from your colorscheme.

![Default layout](assets/showcase/default.png)

<details>
<summary>Lua configuration</summary>

```lua
require("irodori").setup()
```

</details>

### Minimal

A quiet editing surface with just the filename, cursor position, and line
numbers. No tabline or winbar.

![Minimal layout](assets/showcase/minimal.png)

<details>
<summary>Lua configuration</summary>

```lua
vim.o.signcolumn = "no"

require("irodori").setup({
  statusline = {
    left = { "filename" },
    right = { "position" },
  },
  tabline = { showtabline = 0 },
  winbar = { left = {} },
  statuscolumn = { left = { "number" } },
})
```

</details>

### Split-focused

A separate statusline in each window, centered filenames, and filetypes in
the winbars. Diagnostics and cursor positions are visible for each split.

![Split-focused layout](assets/showcase/splits.png)

<details>
<summary>Lua configuration</summary>

```lua
require("irodori").setup({
  statusline = {
    laststatus = 2,
    left = { "mode" },
    center = { "filename" },
    right = { "diagnostics", "position" },
    separator = " · ",
  },
  winbar = {
    left = { "filepath" },
    right = { "filetype" },
  },
})
```

</details>

### Color accents

Custom highlight groups give the filename and cursor position their own color
blocks. A Lua component shows the encoding only when the statusline is wide
enough.

![Color accents layout](assets/showcase/accents.png)

<details>
<summary>Lua configuration</summary>

```lua
vim.api.nvim_set_hl(0, "IrodoriFile", {
  fg = "#15202b", bg = "#8bd5ca", bold = true,
})
vim.api.nvim_set_hl(0, "IrodoriPosition", {
  fg = "#15202b", bg = "#c6a0f6", bold = true,
})

require("irodori").setup({
  statusline = {
    left = {
      "mode",
      { format = " %t%m%r ", hl = "IrodoriFile" },
      "vcs",
    },
    center = { "filetype" },
    right = {
      "diagnostics",
      function(ctx)
        if ctx.width > 90 then
          return { text = vim.bo[ctx.buf].fileencoding, hl = "Comment" }
        end
      end,
      "progress",
      { format = " %l:%c ", hl = "IrodoriPosition" },
    },
    separator = " · ",
  },
})
```

</details>

### Modern Powerline

Rounded, mode-colored pills, file icons on clickable buffer tabs, Git/jj and
diagnostic icons, active/inactive window breadcrumbs, and a highlighted
relative-number gutter. Requires a Nerd Font in your terminal or GUI.
The encoding shows a bomb icon only when the buffer has a BOM.

![Powerline layout](assets/showcase/powerline.png)

<details>
<summary>Lua configuration</summary>

This defines its own UI accents while keeping the editor's syntax colors.
The accents are reapplied whenever the colorscheme changes.

```lua
local c = {
  bg = "#191b29", surface = "#2a3044", fg = "#c0caf5",
  muted = "#8993b5", blue = "#7aa2f7", cyan = "#7dcfff",
  purple = "#bb9af7", green = "#9ece6a", orange = "#ff9e64",
  pink = "#f7768e", yellow = "#e0af68",
}

vim.o.termguicolors = true
vim.o.number = true
vim.o.relativenumber = true
vim.o.signcolumn = "yes"
vim.o.showmode = false
vim.o.ruler = false

local highlights = {}
local function hl(name, fg, bg, bold)
  highlights[name] = { fg = fg, bg = bg, bold = bold }
  return name
end

local function accent(name, fg, bg, bold)
  return hl("IrodoriModern" .. name, fg, bg, bold)
end

local function paint(group, format)
  return "%#" .. group .. "#" .. format .. "%*"
end

local function pill(name, bg, fg)
  local body = accent(name, fg, bg, true)
  local cap = accent(name .. "Cap", bg, c.bg)
  return function(format)
    return {
      format = paint(cap, "") .. paint(body, " " .. format .. " ") .. paint(cap, ""),
    }
  end
end

hl("StatusLine", c.fg, c.bg)
hl("TabLineFill", c.fg, c.bg)
hl("TabLine", c.muted, c.bg)
hl("WinBar", c.fg, c.bg)
hl("WinBarNC", c.muted, c.bg)

local file_icons = {
  lua = "", markdown = "", md = "", python = "", py = "",
  rust = "", rs = "", javascript = "", js = "",
  typescript = "", ts = "", json = "", toml = "",
  yaml = "", yml = "", sh = "",
}

local function file_icon(buf, name)
  local icon = file_icons[vim.bo[buf].filetype]
  if icon then return icon end
  local ext = (name or vim.api.nvim_buf_get_name(buf)):match("%.([^./\\]+)$")
  return file_icons[ext] or ""
end

local modes = {
  n = { " NORMAL", c.blue },
  i = { " INSERT", c.green },
  v = { " VISUAL", c.purple },
  V = { " V-LINE", c.purple },
  ["\22"] = { " V-BLOCK", c.purple },
  s = { " SELECT", c.purple },
  S = { " S-LINE", c.purple },
  ["\19"] = { " S-BLOCK", c.purple },
  R = { " REPLACE", c.pink },
  c = { " COMMAND", c.yellow },
  t = { " TERMINAL", c.green },
  r = { " PROMPT", c.yellow },
  ["!"] = { " SHELL", c.orange },
  other = { " OTHER", c.orange },
}

local mode_blocks = {}
for key, mode in pairs(modes) do
  local name = "Mode" .. mode[1]:gsub("[^%w]", "")
  mode_blocks[key] = pill(name, mode[2], c.bg)(mode[1])
end

local diagnostic_icons = { error = "", warn = "", info = "", hint = "" }
local severity = vim.diagnostic.severity
vim.diagnostic.config({
  signs = { text = {
    [severity.ERROR] = diagnostic_icons.error,
    [severity.WARN] = diagnostic_icons.warn,
    [severity.INFO] = diagnostic_icons.info,
    [severity.HINT] = diagnostic_icons.hint,
  } },
})

local file = pill("File", c.surface, c.cyan)
local path_active = pill("PathActive", c.surface, c.cyan)
local path_inactive = pill("PathInactive", c.surface, c.muted)
local branch = accent("Branch", c.green, c.bg, true)
local muted = accent("Muted", c.muted, c.bg)
local number = accent("Number", c.muted, c.bg)
local current = accent("CurrentNumber", c.bg, c.blue, true)
hl("IrodoriTabActive", c.bg, c.purple, true)
local filetype = pill("Type", c.surface, c.purple)(" %y")
local position = pill("Position", c.purple, c.bg)(" %l:%c")
local progress = pill("Progress", c.green, c.bg)(" %p%%")
local brand = pill("Brand", c.blue, c.bg)(" irodori")
local session = pill("Session", c.surface, c.cyan)(" %{tabpagenr('$')}")

require("irodori").setup({
  highlights = highlights,
  components = {
    buffers = {
      label = function(buf, name)
        return file_icon(buf, name) .. " " .. name
      end,
    },
    diagnostics = {
      labels = {
        error = diagnostic_icons.error .. " ",
        warn = diagnostic_icons.warn .. " ",
        info = diagnostic_icons.info .. " ",
        hint = diagnostic_icons.hint .. " ",
      },
    },
    vcs = {
      prefixes = { git = " ", jj = " jj " },
      hl = branch,
    },
  },
  statusline = {
    left = {
      function()
        return mode_blocks[vim.api.nvim_get_mode().mode:sub(1, 1)] or mode_blocks.other
      end,
      function(ctx) return file(file_icon(ctx.buf) .. " %<%t%m%r") end,
      "vcs",
    },
    center = {
      function(ctx)
        if ctx.width > 96 then
          local buf = vim.bo[ctx.buf]
          local encoding = buf.fileencoding ~= "" and buf.fileencoding or vim.o.encoding
          local bom = buf.bomb and " " or ""
          return { text = " " .. encoding .. bom .. "   " .. buf.fileformat, hl = muted }
        end
      end,
    },
    right = {
      "diagnostics",
      filetype,
      position,
      progress,
    },
  },
  tabline = {
    left = { brand, "buffers" },
    right = { "tabs", session },
  },
  winbar = {
    left = {
      function(ctx)
        local path = ctx.active and path_active or path_inactive
        return path(" %<%f%m%r")
      end,
    },
    right = {
      function(ctx)
        return { text = file_icon(ctx.buf) .. " " .. vim.bo[ctx.buf].filetype, hl = muted }
      end,
    },
  },
  statuscolumn = {
    left = {
      "sign",
      "fold",
      function(ctx)
        local focused = ctx.active and ctx.relnum == 0 and ctx.virtnum == 0
        local value = ctx.virtnum == 0 and (ctx.relnum == 0 and ctx.lnum or ctx.relnum) or ""
        return {
          format = "%=" .. (focused and " " or "") .. value .. " ",
          hl = focused and current or number,
        }
      end,
    },
  },
})
```

</details>

### Floating command line

A centered command palette with an accent and icon for each prompt type.
Neovim still handles the actual command editing, history, search, and completion.

![Floating command palette](assets/showcase/cmdline.png)
![Floating search prompt](assets/showcase/cmdline-search.png)

<details>
<summary>Lua configuration</summary>

```lua
vim.api.nvim_set_hl(0, "IrodoriPaletteBody", { fg = "#c0caf5", bg = "#24283b" })
vim.api.nvim_set_hl(0, "IrodoriPaletteCommand", { fg = "#7aa2f7", bg = "#24283b", bold = true })
vim.api.nvim_set_hl(0, "IrodoriPaletteSearch", { fg = "#9ece6a", bg = "#24283b", bold = true })
vim.api.nvim_set_hl(0, "IrodoriPaletteExpression", { fg = "#bb9af7", bg = "#24283b", bold = true })

require("irodori").setup({
  cmdline = {
    width = 64,
    row = 0.25,
    border = "rounded",
    normal_hl = "IrodoriPaletteBody",
    icons = { [":"] = "", ["/"] = "", ["?"] = "", ["="] = "", [""] = "" },
    highlights = {
      [":"] = "IrodoriPaletteCommand",
      ["/"] = "IrodoriPaletteSearch",
      ["?"] = "IrodoriPaletteSearch",
      ["="] = "IrodoriPaletteExpression",
    },
  },
})
```

Type `:`, `/`, or `?` to open the corresponding prompt. The screenshots show
`:lua vim.diagnostic.open_float()` and `/config` before pressing Enter.

</details>

### Floating notifications

Color-coded `vim.notify()` toasts stack in the top-right corner. See
[Notifications](#notifications) for options, history, and dismissal.

![Floating notification stack](assets/showcase/notifications.png)

<details>
<summary>Lua configuration and demo</summary>

```lua
require("irodori").setup({
  notifications = {
    position = "top-right",
    timeout = 4000,
    max_width = 50,
    max_height = 6,
    max_visible = 4,
    history_limit = 100,
    border = "rounded",
    icons = {
      [vim.log.levels.INFO] = "",
      [vim.log.levels.WARN] = "",
      [vim.log.levels.ERROR] = "",
    },
  },
})
```

Run these calls together after setup to reproduce the stack:

```lua
vim.notify("Saved lua/app.lua", vim.log.levels.INFO, { title = "Editor" })
vim.notify("2 unused variables", vim.log.levels.WARN, { title = "Diagnostics" })
vim.notify("Tests failed\nCheck the output for details.", vim.log.levels.ERROR, { title = "Tests" })
```

</details>

## Defaults

| Surface | Default |
| --- | --- |
| Statusline | Mode, filename, Git/jj information, diagnostics, filetype, position, progress |
| Tabline | Clickable listed buffers, tabpage numbers when multiple tabs exist |
| Winbar | Relative file path, modified and readonly flags |
| Statuscolumn | Native signs, folds, and numbers |
| Notifications | Disabled; optional floating toasts for `vim.notify()` |
| Command line | Disabled; optional floating command and search prompts |

Mode, filename, cursor-position, and active-tab accents are derived from the
current colorscheme and refreshed when you switch colorschemes. The mode color
also changes as you enter insert, visual, or other modes.
Ordinary Neovim highlight groups are left untouched. Git branches and jj change
IDs are detected automatically, with jj taking precedence in colocated repositories.
Git integrations with gitsigns.nvim or mini.git are reused when available; otherwise
VCS information is queried asynchronously and cached by repository. No commands run
during redraw. Line numbers and fold/sign columns respect Neovim's existing window options.

## Customize

Replace any section with a list of built-in component names, literal text/format
specifications, or Lua functions. Unspecified sections keep their defaults; use
`{}` to clear a section or `false` to leave an entire surface alone.

```lua
require("irodori").setup({
  statusline = {
    left = { "mode", "filename", "vcs" },
    center = {},
    right = {
      "diagnostics",
      function(ctx)
        if ctx.width > 90 then
          return { text = vim.bo[ctx.buf].fileencoding, hl = "Comment" }
        end
      end,
      "position",
    },
    laststatus = 3,
    separator = " · ",
  },
  tabline = { showtabline = 1 },
  winbar = false,
  statuscolumn = { left = { "fold", "sign", "number" } },
})
```

Each bar or column accepts `left`, `center`, `right`, and `separator` (literal text;
space by default, empty for statuscolumn). A component can be:

- A built-in name: `mode`, `filename`, `filepath`, `vcs`, `diagnostics`, `filetype`,
  `position`, `progress`, `buffers`, `tabs`, `sign`, `fold`, `number`.
- `{ text = "100%", hl = "Comment" }`: literal text, optionally highlighted.
- `{ format = "%l:%c", hl = "Comment" }`: native statusline format, optionally highlighted.
- A function returning a literal string, one of the tables above, or `nil` to hide it.

To customize built-in labels without replacing their caching or click handling,
pass a `components` table to `setup()`:

| Option | Meaning |
| --- | --- |
| `components.buffers.label` | `function(buf, name)` returning a literal buffer label (or `nil` for the usual name). The modified `+` suffix and click handling are preserved. Names and filetype changes invalidate the label cache. |
| `components.diagnostics.labels` | Literal prefixes for `error`, `warn`, `info`, and `hint`, including any desired spacing. Unspecified prefixes keep `E`, `W`, `I`, and `H`; an empty string shows only the count. |
| `components.vcs.prefixes` | Literal prefixes for `git` and `jj`; defaults are `""` and `"jj "`. Prefixes are shown only when a VCS label is available. |
| `components.vcs.hl` | Highlight group for the VCS label, default `Comment`. |

These options can be used with icons from any font, as in the Modern Powerline
example, without adding a runtime dependency or changing the default layout.

The generated highlights are `IrodoriModeNormal`, `IrodoriModeInsert`,
`IrodoriModeVisual`, `IrodoriModeReplace`, `IrodoriModeCommand`,
`IrodoriFilename`, `IrodoriCursor`, and `IrodoriTabActive`.
Plain built-in `filename` and `position` components remain unstyled for custom layouts.

Use `highlights` to register custom groups or override generated groups. The
values use Neovim's `nvim_set_hl()` format. Irodori applies them after its defaults
at setup and after each colorscheme change. A component's `hl` value only
references a group; it does not register it for reapplication. The color aliases
`"fg"` and `"bg"` leave the color unset when the scheme omits the corresponding
`Normal` color (for example, a transparent background).

```lua
require("irodori").setup({
  highlights = {
    MyFile = { fg = "#7dcfff", bg = "#2a3044" },
  },
  statusline = {
    left = { { format = " %t ", hl = "MyFile" } },
  },
})
```

Functions receive `ctx.surface`, `ctx.win`, `ctx.buf`, `ctx.active`, and `ctx.width`.
Statuscolumn functions also receive `ctx.lnum`, `ctx.relnum`, and `ctx.virtnum`.
Keep them fast and side-effect-free; Neovim evaluates them during redraw.

`require("irodori").disable()` removes Irodori's options and autocmds, restoring
previous option values where Irodori still owns them. Call `setup()` again to
reconfigure. Existing window-local statusline and winbar overrides take precedence.

## Notifications

`notifications = true` enables floating `vim.notify()` toasts without requiring
an icon font. See the [showcase](#floating-notifications) for the illustrated
configuration and demo.

The four corner positions are `top-left`, `top-right`, `bottom-left`, and
`bottom-right`. Newest notifications appear closest to the chosen corner.
Older notifications that no longer fit remain available in history; the
visible stack is bounded by `max_visible`. Long messages wrap and are capped
at `max_height` display lines.

Use `highlights = { [vim.log.levels.ERROR] = "MyError" }` to customize the
border and title colors, and `format = function(entry) return entry.message end`
to customize the message body (return `nil` to suppress the toast).
If the formatter raises an error or returns a value other than a string or
`nil`, the original message is displayed instead.
Entries include `message`, `level`, `title`, and `time` (Unix seconds).

Standard `vim.notify("Saved", vim.log.levels.INFO, { title = "Editor" })`
works from plugins and scheduled callbacks. A per-call `timeout` overrides
the default; `0` keeps the toast until dismissed or displaced from the stack.
With notifications enabled, `:IrodoriNotifications` opens a scrollable split
with the current session's history, newest first. Press `q` to close it.
Irodori leaves existing or replacement global commands with that name in place.
`require("irodori.notify").history()` returns the session's bounded history,
oldest first, and `require("irodori.notify").dismiss()` closes all toasts.
Disabling or reconfiguring Irodori clears the stack and history and restores
the previous `vim.notify` if Irodori still owns it. Native command messages
and `:messages` are unaffected.

## Command line

Set `cmdline = true` to enable the floating command line without an icon font.
See the [showcase](#floating-command-line) for a colored palette configuration.

| Option | Default / meaning |
| --- | --- |
| `width` | `64` content cells, clamped to the editor width |
| `row` | `0.25`, vertical position between the top (`0`) and bottom (`1`) of the available editor area |
| `max_height` | `6` display rows, including wrapped input and multiline command context |
| `border` | `rounded`; also supports `single`, `double`, and `solid` |
| `icons` | Optional icon per command-line type, keyed by `:`, `/`, `?`, `=`, or the empty string for `input()` |
| `titles` | Optional title overrides per command-line type |
| `highlights` | Optional prompt, title, and border highlight groups per command-line type |
| `normal_hl` | `NormalFloat`, the highlight group for the input area |

The window is non-focusable and edited from the keyboard; clicking it does not
move the command-line cursor. Commands, mappings, history, incremental search,
completion, and `input()` remain native. The command-line presentation uses
Neovim's experimental `ext_cmdline` UI extension. Do not enable it alongside
another plugin that replaces the command line. GUIs that already request
external command-line presentation at setup are left alone.

Completion plugins that honor `vim.g.ui_cmdline_pos`, such as blink.cmp, can
anchor their menu to the floating prompt without extra configuration.

Input prompts opened while Neovim locks editing (for example, from an
expression mapping) use the native command line until the prompt closes,
even when invoked with `:noautocmd` or with command-line events ignored.

Disabling Irodori or setting `cmdline = false` on a subsequent `setup()`
restores the native command line.

## Performance

Static layouts compile directly to native option strings (including the default
winbar and statuscolumn). Dynamic layouts use normal Neovim statusline evaluation;
diagnostic counts and buffer names are cached and updated on relevant events.
No timers or background workers are needed for the native bars. Notification
timeouts run only for live toasts. The floating command line redraws on UI
events and checks for locked prompts only during command-line input or recovery.
VCS subprocesses run only on relevant events.

## Direction

Keep the native UI fast and configurable first. Native message presentation
is planned as another independent, optional surface.
