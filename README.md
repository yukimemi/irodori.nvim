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
irodori is on the runtime path. No extra plugins or icon fonts are required.

All screenshots use the same two splits, an ordinary Git repository, sample
diagnostics, and Neovim's built-in `default` colorscheme. To match the colors and
editor options in the screenshots, use this before the layout of your choice:

```lua
vim.o.background = "dark"
vim.o.termguicolors = true
vim.cmd.colorscheme("default")
vim.o.number = true
vim.o.signcolumn = "yes"
vim.o.showmode = false
vim.o.ruler = false
```

### Default

One global statusline with mode, filename, and cursor-position color blocks.
The active buffer tab and window paths use accents from your colorscheme.

![Default layout](assets/showcase/default.png)

```lua
require("irodori").setup()
```

### Minimal

A quiet editing surface with just the filename, cursor position, and line
numbers. No tabline or winbar.

![Minimal layout](assets/showcase/minimal.png)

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

### Split-focused

A separate statusline in each window, centered filenames, and filetypes in
the winbars. Diagnostics and cursor positions are visible for each split.

![Split-focused layout](assets/showcase/splits.png)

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

### Color accents

Custom highlight groups give the filename and cursor position their own color
blocks. A Lua component shows the encoding only when the statusline is wide
enough.

![Color accents layout](assets/showcase/accents.png)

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
