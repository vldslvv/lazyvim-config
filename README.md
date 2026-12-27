# Neovim configuration

Personal LazyVim configuration using Catppuccin Frappe, Telescope, Neo-tree,
Blink completion, Neogit/Diffview+, Neotest, and nvim-dap.

## Setup and dependencies

Use Neovim 0.12+ for the current lockfile. Install Git, ripgrep (`rg`), a C
compiler, and the build tools required by your projects. Telescope's native
fzf extension also needs `make`. Run `:Lazy`, `:Mason`, and `:checkhealth` after
installing the configuration. Commit `lazy-lock.json` when deliberately updating
plugins so the selected versions can be restored with `:Lazy restore`.

Mason installs configured language servers and tools, including clang-format,
Ruff, HLint, debugpy, and codelldb. Haskell uses GHCup's HLS and GHC from `PATH`
instead of Mason's HLS. Python projects should have a virtual environment;
`<leader>cv` selects one. The debugger runs Mason's debugpy adapter with the
selected project interpreter. The optional terminal shortcuts require `codex`,
`agent` (Cursor CLI), `claude`, or `opencode` on `PATH`, depending on the shortcut.

DAP breakpoints are saved on file writes, buffer unloads, and normal Neovim exit,
then restored when their files open (or when DAP first loads). Conditions, hit
counts, and log messages are retained in `stdpath("state")/dap-breakpoints`, keyed
by absolute file path; existing breakpoint keys and commands work unchanged.

### Run or debug C++ tests

Configure a debug build with CTest enabled once. Save your changes, set a
breakpoint with `F9`, put the cursor inside a Catch2 `TEST_CASE` and press
`<leader>td` to debug or `<leader>tr` to run. Neotest recognizes `test_*.cpp`
and `*_test.cpp` (also `.cc` and `.cxx`).

Every Neotest CTest launch runs an incremental CMake build before looking up
tests. This includes file (`<leader>tt`), directory (`<leader>tT`), last
(`<leader>tl`) and summary runs. Directory runs build the selected
test targets together. If a test file has no matching executable target,
the default build runs. The first run can reconfigure the existing build
directory to request CMake target information using the cached toolchain.

A CMake notification shows which targets are rebuilding when Make or Ninja
reports compilation, linking or generation. Up-to-date runs stay quiet.
Compilation errors open Quickfix and cancel the launch. Unsaved C, C++ or
CMake buffers in the project prompt a warning and remain unsaved.

In C and C++ buffers, starting **Launch file** with `F5` checks the selected
executable's target when it is inside a CMake build directory. Continuing
an active session skips the build. `Ctrl-F5` checks the build again when
replaying a CTest debug session. Use `<leader>tl` to rerun through Neotest
and refresh its test markers.

For example, in `~/ccode/parallel-translation`, run `make build` once and open
`tests/graph/test_graph.cpp`. Set a breakpoint on the `check_graph` call in
the reverse-chain test, press `<leader>td`, then `F5` to continue. The adapter
in `lua/local_plugins/neotest_ctest.lua` also maps the rewritten source paths
in that project's `test_integration` binary back to your home directory.

### Run TypeScript tests

Neotest uses the project's Vitest installation. Open a `*.test.ts` or
`*.spec.ts` file and press `<leader>tt` to run the file or `<leader>tr` to run
the nearest test. Use `<leader>to` to see that test's output.

## Configuration

- `lua/config/lazy.lua`: plugin imports and the `vldslvv/LazyVim` fork on
  `patch/custom`. The installed fork's patch is titled “Override Upstream URLs”.
  Keep this source choice explicit when syncing upstream; the helper script is
  `scripts/sync_fork_and_rebase.sh`.
- `lua/config/options.lua`: preferences, language flags, and layout dimensions.
  Rust, Haskell, Helm, and TypeScript are enabled by default. Go, Terraform, and
  GitLab CI support are disabled by default. Set `vim.g.helm_enabled = false` and
  restart Neovim to disable Helm chart support.
  Set `vim.g.typescript_enabled = false` to disable TypeScript and Vitest,
  or `vim.g.terraform_enabled = true` to enable Terraform. Restart Neovim
  after changing these flags.
  Set `vim.g.gitlab_ci_enabled = true` and restart Neovim to enable GitLab CI navigation.
  Set `vim.g.ai_terminal = "codex"` (default) or `"cursor"` to choose the assistant
  opened by `<leader>wa`; restart Neovim after changing it.
- `lua/plugins/`: overrides and integrations for individual plugins.
- `lua/local_plugins/`: local session restoration and DAP breakpoint persistence modules.
- Language extras are imported in `lazy.lua`; the empty extras list in
  `lazyvim.json` does not mean language support is disabled.

Formatting on save is disabled globally and enabled for Lua. C/C++ formatting
uses the project's `.clang-format` or `_clang-format`; without either,
clang-format uses its standard LLVM fallback. To apply the preferred four-space
style to a project, add a `.clang-format` containing:

```yaml
BasedOnStyle: LLVM
UseTab: Never
IndentWidth: 4
```

Blink is disabled in Markdown and plain text. In code, Enter accepts completion
when the popup is visible; otherwise it inserts a newline. Ctrl-Y also accepts
completion. Automatic popups are suppressed in comments and Git commit messages.
Toggle automatic popups during the session with `<leader>u.`; `<C-Space>` still
opens completion manually in code. Set `vim.g.blink_enable_auto_completion` in
`options.lua` to change the startup default (currently true). `vim-illuminate` highlights
LSP symbol references when a supporting server is attached; otherwise it matches
case-sensitive whole words throughout the buffer, including comments and strings.
It excludes the occurrence under the cursor and skips special buffers and floating
windows. The delay is about 200 ms in normal mode and 300 ms in insert mode.
Its native range handling and refresh lifecycle apply; highlighting is disabled
above 10,000 lines.

Automatic LSP hover is disabled by default. Set `vim.g.autohover_enabled = true`
in `lua/config/options.lua` to enable it. It uses the existing idle delay and
shows documentation without taking focus, only in normal editing buffers with
a hover-capable LSP client. Special buffers and floating windows are skipped;
shell, JSON, and TOML files are supported. Neovim's native floating preview
displays the documentation. Noice provides the command-line popup
and message UI, with its LSP hover override disabled. Snacks handles notifications.

For C++, press `K` to see the signature and Doxygen documentation, then `K`
again to scroll the popup. Press `q` to close it. Neovim launches clangd with
its own `XDG_CONFIG_HOME`, so clangd reads this repo's `clangd/config.yaml`
in place of `~/.config/clangd/config.yaml`. Hovers show the underlying types
of aliases, and inlay hints have no type name length limit. Clangd formats
Doxygen comments in hovers and completions. Project `.clangd` files still apply.

When clangd reports `auto` for a C++ variable, manual `K` also checks the
`auto` keyword at its declaration in the current file and cached inlay hints.
If neither helps, the original documentation stays intact. Run
`:lua vim.g.cpp_smart_hover = false` to switch back to standard hover for
the session, or set the same option in `lua/config/options.lua` at startup.
Automatic previews and other languages are unaffected.

Snacks handles text input prompts, and Telescope handles selection dialogs via
`telescope-ui-select.nvim`. Browser Markdown previews use `live-preview.nvim`;
`<leader>cp` toggles the server, while `:LivePreview start`, `:LivePreview close`,
and `:LivePreview pick` provide direct control. In-buffer Markdown rendering is
still provided by `render-markdown.nvim`.

Neogit's diff integration uses the maintained `diffview-plus.nvim` fork with
the existing `:DiffviewOpen` and `:DiffviewFileHistory` commands. The old Terraform
state picker (`:Telescope terraform state_list`) is disabled; use the Terraform
CLI for state operations. When `vim.g.terraform_enabled` is true, the Terraform
extra enables `terraform-ls` for completion, hover, definitions (`gd`), and
references (`gr`), plus the documentation picker. TFLint and `terraform validate`
provide diagnostics through nvim-lint. Formatting stays manual (`<leader>cf`).
The Terraform CLI must be available on `PATH` for validation and formatting;
Mason installs `terraform-ls` and TFLint. Configure provider-specific TFLint
plugins in each project's `.tflint.hcl` and run `tflint --init` in that project.

## Custom keys

`<leader>` is Space. Standard LazyVim bindings remain available unless overridden.

| Key | Action |
| --- | --- |
| `jk` | Leave insert or terminal mode |
| `Alt-Enter` | Insert a newline without inherited indentation |
| `Alt-N` / `Alt-P` | Illuminate next / previous reference, if unbound; wrapping follows `wrapscan` |
| `<leader>wt` | Shell in the current window |
| `<leader>we` | Find existing terminals (including hidden terminals) |
| `<leader>wr` | Rename the current terminal |
| `<leader>wa` / `wc` / `wz` | Selected assistant (Codex or Cursor) / Claude / opencode terminal |
| `<leader>er` / `ec` | Toggle Neo-tree at project root / current directory |
| `<leader>eg` / `eb` / `ee` | Git tree / buffer tree / focus tree |
| `<leader>fA` / `sA` | Find / grep hidden and ignored files |
| `<leader>bf` | Recent buffers |
| `<leader>gn` | Neogit |
| `Alt-s` | Flash Treesitter selection |
| Visual `S` | Surround selection |
| `gpd` / `gpt` / `gpi` / `gP` | Preview definition / type / implementation / close previews |
| `<leader>cv` | Select Python environment |
| `<leader>cp` | Toggle browser Markdown preview |
| `<leader>tr` / `<leader>td` | Run / debug the nearest test with Neotest |
| `F5` / `Shift-F5` / `Ctrl-F5` | Debug continue / stop / run last |
| `F10` / `F11` / `Shift-F11` | Step over / into / out |
| `F9` / `Shift-F9` / `F6` | Breakpoint / conditional breakpoint / pause |
| `<leader>du` / `dU` / `dv` | Toggle DAP UI / reset layout / toggle variable text |

All terminal buffers, including those opened with `:terminal`, can be replaced
with a file in the same window through Telescope and Neo-tree's normal open or
window picker actions. Their jobs continue in hidden, listed buffers, available
through `<leader>we`. Telescope keeps its native selection actions, including
explicit split commands. Persistence sessions preserve tab order, the selected
tab and pane, Neogit status views (including splits and shared views), and each
tab's Neo-tree visibility, source, root, and position. Pane metadata is stored
inside the session file, so quitting an unused editor keeps the previous session
intact. Opening Neo-tree or Neogit starts session saving even without opening a
file; visible utility panes are saved and restored too. Existing sessions gain
the full pane metadata when saved again.

Restoring a newly saved terminal pane starts its original launch command in its
original working directory. A plain `:terminal` starts a fresh shell with empty
scrollback. Commands typed into the previous shell are not replayed.

Run `python3 tests/session_restore.py` to check that restored Neo-tree panes keep
their saved sizes after splitting and closing an editing window, and that the
status line stays at the bottom in every restored tab. The check uses isolated
Neovim processes with your installed plugins, including Noice. Use `--plugins PATH`
if they are outside the default Neovim data directory. It also checks utility-only
sessions and that an unused editor preserves the previous session.

To switch terminals, leave terminal mode with `jk`, then press Space → w → e.
The Telescope picker searches terminal titles and buffer names,
with a preview of recent output. Enter opens the selected terminal in the current
window; press `i` to type into it. Escape cancels the picker. Hidden terminal jobs
keep running, and no new shell is created when selecting an existing terminal.

Terminal labels in bufferline show a purpose and the terminal's current title,
such as `Shell · npm test` or `Backend · ~/project`. Labels fit within 32 display
columns; long titles shorten from the left, keeping the purpose and the end of
the title, such as `Shell · …/code/lazyvim-starter`.
The title comes from Neovim's `b:term_title`:
the shell or terminal program controls it, so it may change back to a directory
when a command finishes. An empty title shows just the purpose. This uses only
bufferline's `name_formatter`, without shell scripts or command tracking.

To rename a terminal's purpose, press `jk`, then Space → w → r and enter a label
such as `Backend` or `Tests`. Canceling or submitting an empty name keeps the
current purpose. The terminal picker shows the purpose and searches shell titles
and buffer names as well.
