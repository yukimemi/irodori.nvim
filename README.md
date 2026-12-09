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
setup = { main = "irodori", opts = {} }
```

Or with [lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{ "yukimemi/irodori.nvim", opts = {} }
```

With any other plugin manager, add the plugin and call:

```lua
require("irodori").setup()
```

## Showcase

Pick one layout below and paste its Lua block into your Neovim configuration after
irodori is on the runtime path. No extra plugins are required; the Powerline
layout is the only example that needs a font with Powerline glyphs.

All screenshots use the same two splits, an ordinary Git repository, sample
diagnostics, and Neovim's built-in `default` colorscheme. To match the colors and
editor options in the screenshots, use this before the layout of your choice:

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

### Powerline

A full, colorful makeover: a fixed pastel palette, angled segments that follow
the current mode, clickable buffer tabs, active/inactive breadcrumbs, and
relative line numbers with a highlighted current line. Use a terminal or GUI
font with Powerline glyphs (for example, a [Nerd Font](https://www.nerdfonts.com/)).

![Powerline layout](assets/showcase/powerline.png)

<details>
<summary>Lua configuration</summary>

Apply this after your colorscheme. It defines its own UI accents while keeping
the editor's syntax colors.

```lua
local c = {
  base = "#1e1e2e", surface = "#313244", text = "#cdd6f4",
  muted = "#a6adc8", blue = "#89b4fa", teal = "#94e2d5",
  mauve = "#cba6f7", green = "#a6e3a1", peach = "#fab387",
  pink = "#f5c2e7", red = "#f38ba8", yellow = "#f9e2af",
}

vim.o.termguicolors = true
vim.o.number = true
vim.o.relativenumber = true
vim.o.signcolumn = "yes"
vim.o.showmode = false
vim.o.ruler = false

local function hl(name, fg, bg, bold)
  vim.api.nvim_set_hl(0, name, { fg = fg, bg = bg, bold = bold })
  return name
end

local function accent(name, fg, bg, bold)
  return hl("IrodoriPowerline" .. name, fg, bg, bold)
end

local function paint(group, format)
  return "%#" .. group .. "#" .. format .. "%*"
end

local function segment(name, format, bg, fg)
  return { format = " " .. format .. " ", hl = accent(name, fg or c.base, bg, true) }
end

local function edge(name, glyph, fg, bg)
  return { format = glyph, hl = accent(name, fg, bg) }
end

hl("StatusLine", c.text, c.base)
hl("TabLineFill", c.text, c.base)
hl("TabLine", c.muted, c.base)
hl("WinBar", c.text, c.base)
hl("WinBarNC", c.muted, c.base)

local modes = {
  n = { "NORMAL", c.blue },
  i = { "INSERT", c.green },
  v = { "VISUAL", c.mauve },
  V = { "V-LINE", c.mauve },
  ["\22"] = { "V-BLOCK", c.mauve },
  s = { "SELECT", c.pink },
  S = { "S-LINE", c.pink },
  ["\19"] = { "S-BLOCK", c.pink },
  R = { "REPLACE", c.red },
  c = { "COMMAND", c.yellow },
  t = { "TERMINAL", c.green },
  r = { "PROMPT", c.yellow },
  ["!"] = { "SHELL", c.peach },
  other = { "OTHER", c.peach },
}

local mode_blocks = {}
for key, mode in pairs(modes) do
  local name = "Mode" .. mode[1]:gsub("%W", "")
  local badge = accent(name, c.base, mode[2], true)
  local cap = accent(name .. "Edge", mode[2], c.teal)
  mode_blocks[key] = { format = paint(badge, " " .. mode[1] .. " ") .. paint(cap, "") }
end

local function breadcrumb(name, fg, bg)
  local path = accent(name, fg, bg, true)
  local cap = accent(name .. "Edge", bg, c.base)
  return { format = paint(path, " %<%f%m%r ") .. paint(cap, "") }
end

local active_path = breadcrumb("PathActive", c.base, c.teal)
local inactive_path = breadcrumb("PathInactive", c.muted, c.surface)
local muted = accent("Muted", c.muted, c.base)
local number = accent("Number", c.muted, c.base)
local current = accent("CurrentNumber", c.base, c.peach, true)
local space = { text = " " }

require("irodori").setup({
  statusline = {
    separator = "",
    laststatus = 3,
    left = {
      function()
        return mode_blocks[vim.api.nvim_get_mode().mode:sub(1, 1)] or mode_blocks.other
      end,
      segment("File", "%<%t%m%r", c.teal),
      edge("FileEdge", "", c.teal, c.base),
      space,
      "vcs",
    },
    center = {
      function(ctx)
        if ctx.width > 90 then
          local buf = vim.bo[ctx.buf]
          local encoding = buf.fileencoding ~= "" and buf.fileencoding or vim.o.encoding
          return { text = encoding .. " · " .. buf.fileformat, hl = muted }
        end
      end,
    },
    right = {
      "diagnostics",
      space,
      edge("TypeEdge", "", c.peach, c.base),
      segment("Type", "%y", c.peach),
      edge("PositionEdge", "", c.mauve, c.peach),
      segment("Position", "%l:%c", c.mauve),
      edge("ProgressEdge", "", c.green, c.mauve),
      segment("Progress", "%p%%", c.green),
    },
  },
  tabline = {
    separator = "",
    left = {
      segment("Brand", "IRODORI", c.pink),
      edge("BrandEdge", "", c.pink, c.base),
      space,
      "buffers",
    },
    right = {
      "tabs",
      space,
      edge("TabEndEdge", "", c.blue, c.base),
      segment("TabEnd", "NVIM", c.blue),
    },
  },
  winbar = {
    separator = "",
    left = { function(ctx) return ctx.active and active_path or inactive_path end },
    right = {
      edge("WinTypeEdge", "", c.surface, c.base),
      segment("WinType", "%y", c.surface, c.text),
    },
  },
  statuscolumn = {
    left = {
      "sign",
      "fold",
      function(ctx)
        local value = ctx.virtnum == 0 and (ctx.relnum == 0 and ctx.lnum or ctx.relnum) or ""
        local group = ctx.active and ctx.relnum == 0 and ctx.virtnum == 0 and current or number
        return { format = "%=" .. value .. " ", hl = group }
      end,
    },
  },
})

-- Irodori generates this group during setup; override it afterwards.
hl("IrodoriTabActive", c.base, c.mauve, true)
```

</details>

## Defaults

| Surface | Default |
| --- | --- |
| Statusline | Mode, filename, Git/jj information, diagnostics, filetype, position, progress |
| Tabline | Clickable listed buffers, tabpage numbers when multiple tabs exist |
| Winbar | Relative file path, modified and readonly flags |
| Statuscolumn | Native signs, folds, and numbers |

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

Each surface accepts `left`, `center`, `right`, and `separator` (literal text; space
by default, empty for statuscolumn). A component can be:

- A built-in name: `mode`, `filename`, `filepath`, `vcs`, `diagnostics`, `filetype`,
  `position`, `progress`, `buffers`, `tabs`, `sign`, `fold`, `number`.
- `{ text = "100%", hl = "Comment" }`: literal text, optionally highlighted.
- `{ format = "%l:%c", hl = "Comment" }`: native statusline format, optionally highlighted.
- A function returning a literal string, one of the tables above, or `nil` to hide it.

The generated highlights are `IrodoriModeNormal`, `IrodoriModeInsert`,
`IrodoriModeVisual`, `IrodoriModeReplace`, `IrodoriModeCommand`,
`IrodoriFilename`, `IrodoriCursor`, and `IrodoriTabActive`.
Override them with `vim.api.nvim_set_hl()` after `setup()` or in a `ColorScheme`
autocmd registered after setup. Plain built-in `filename` and `position`
components remain unstyled for custom layouts.

Functions receive `ctx.surface`, `ctx.win`, `ctx.buf`, `ctx.active`, and `ctx.width`.
Statuscolumn functions also receive `ctx.lnum`, `ctx.relnum`, and `ctx.virtnum`.
Keep them fast and side-effect-free; Neovim evaluates them during redraw.

`require("irodori").disable()` removes Irodori's options and autocmds, restoring
previous option values where Irodori still owns them. Call `setup()` again to
reconfigure. Existing window-local statusline and winbar overrides take precedence.

## Performance

Static layouts compile directly to native option strings (including the default
winbar and statuscolumn). Dynamic layouts use normal Neovim statusline evaluation;
diagnostic counts and buffer names are cached and updated on relevant events.
No timers or background workers are needed; VCS subprocesses run only on relevant events.

## Direction

Keep the native UI fast and configurable first. Command-line presentation and
notifications are planned as independent, optional surfaces.
