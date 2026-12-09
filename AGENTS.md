# AGENTS.md

Personal Neovim config (dotfiles), not an application. There is no build, test, or lint step for the code itself. Target: **Neovim v0.13+** — `init.lua` uses `vim.loader`, `vim.keycode`, `require("vim._core.ui2")`; `plugin/options.lua` uses `vim.base64`; multicursor is builtin (`plugin/custom/multicursor.lua`).

## Structure

- `init.lua` — entrypoint: `vim.loader.enable()`, mapleader `<space>`, colorscheme `nordstone`, then `require("config.lazy")`.
- `lua/config/lazy.lua` — bootstraps lazy.nvim, imports `plugins` (→ `lua/plugins/*.lua`, one file per plugin).
- `plugin/` — always-loaded runtime files (NOT lazy-loaded): `options.lua`, `shell.lua`, `keymaps/`, `config/`, `autocmds/`, `custom/`, `filetypes/`.
- `lua/lib/` — shared helpers, re-exported by `lua/lib/init.lua`; access as `require("lib")`.
- `after/ftplugin/` (filetype overrides), `colors/nordstone.lua` (theme), `queries/` (custom tree-sitter queries), `ftdetect/` + `filetype.lua` (custom filetype detection).
- Custom filetypes: `htmlangular`, `caddyfile`; files >500 KB are marked `bigfile` (treesitter/LSP off).
- `readme.md` — the keymap and plugin-feature reference; consult it for "what does key X do" before editing `plugin/keymaps/`.

## Verification

- Format check: `stylua --check lua plugin after colors` (config in `.stylua.toml`: tabs, 120 col).
- Lint: `selene lua plugin after colors` (config in `selene.toml` + `neovim.yml`).
- Smoke-test config load (bootstraps lazy.nvim and installs plugins, needs network):
  `nvim --headless "+lua vim.wait(1500)" +qa`
- CI (`.github/workflows/ci.yml`) runs all three on push/PR. `.github/workflows/backup.yml` only mirrors to Bitbucket.
- `vim.loader.enable()` caches byte-compiled Lua. If a `.lua` edit doesn't take effect, run `:Lazy reload` or `nvim --headless "+lua vim.loader.reset()" +qa`.

## Environment / secrets

- `.nvim.env` is **not** a shell dotenv. It's parsed by `lua/lib/env.lua` (`require("lib").env`). Gitignored; holds secrets. Document new flags in `.nvim.env.template`, never in the live file.
- `exrc=false` is intentional — `.nvim.env` replaces project-local vim config.
- Read values with `T.env.get_bool()`, `T.env.get_list()` (comma-separated, e.g. `LSP_DISABLED_SERVERS`), or `T.env.get()`.

## Conventions

- Lua files are **tab-indented** (StyLua) even though editor defaults set `expandtab`. Preserve tabs; format via conform's `stylua`.
- Module style: `local M = {}` … `return M`, with luadoc `---@param` / `---@return` annotations.
- Plugin specs in `lua/plugins/*.lua` return a lazy spec table; use `local T = require("lib")` for shared helpers.
- `.luarc.json`: LuaJIT runtime; globals `vim`, `Snacks`, `vim.g.*`.

## Versioning

- `lazy-lock.json` is gitignored: plugin versions are not pinned in git. Don't commit it or rely on it for reproducibility.
