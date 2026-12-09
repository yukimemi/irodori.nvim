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

## Defaults

| Surface | Default |
| --- | --- |
| Statusline | Mode, filename, Git/jj information, diagnostics, filetype, position, progress |
| Tabline | Clickable listed buffers, tabpage numbers when multiple tabs exist |
| Winbar | Relative file path, modified and readonly flags |
| Statuscolumn | Native signs, folds, and numbers |

Irodori uses the current colorscheme's highlight groups. Git branches and jj change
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
