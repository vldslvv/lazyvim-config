local M = require("helpers")

-- Equalize code panes, or restore DAP dimensions after the tree settles.
local function equalize_if_side(args)
  if args.position ~= "left" and args.position ~= "right" then
    return
  end
  local dap_layout = require("local_plugins.dap_layout")
  local tab = vim.api.nvim_get_current_tabpage()
  if not dap_layout.visible(tab) then
    vim.cmd("wincmd =")
    return
  end
  vim.schedule(function()
    if vim.api.nvim_get_current_tabpage() ~= tab or not dap_layout.visible(tab) then
      return
    end
    local win = vim.api.nvim_get_current_win()
    package.loaded["dapui"].open({ reset = true })
    if vim.api.nvim_win_is_valid(win) then
      vim.api.nvim_set_current_win(win)
    end
  end)
end

return {
  {
    "nvim-neo-tree/neo-tree.nvim",
    opts = function(_, opts)
      opts = opts or {}
      -- Git changes in another tab (e.g. Neogit) leave this tab's tree dirty.
      vim.api.nvim_create_autocmd("TabEnter", {
        group = vim.api.nvim_create_augroup("NeoTreeTabRefresh", { clear = true }),
        desc = "Refresh stale Neo-tree windows when returning to their tab",
        callback = function()
          local manager = require("neo-tree.sources.manager")
          for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
            local state = manager.get_state_for_window(win)
            if state and state.dirty and state.path then
              manager.navigate(state, state.path)
            end
          end
        end,
      })

      opts.event_handlers = vim.list_extend(opts.event_handlers or {}, {
        { event = "neo_tree_window_after_open", handler = equalize_if_side },
        { event = "neo_tree_window_after_close", handler = equalize_if_side },
      })

      -- Allow files to replace terminals while preserving inherited utility-pane exclusions.
      local excluded = opts.open_files_do_not_replace_types
        or require("neo-tree.defaults").open_files_do_not_replace_types
      opts.open_files_do_not_replace_types = vim.tbl_filter(function(kind)
        return kind ~= "terminal"
      end, excluded)

      return vim.tbl_deep_extend("force", opts, {
        filesystem = {
          bind_to_cwd = true,
          use_libuv_file_watcher = true,
          filtered_items = { hide_dotfiles = false, hide_gitignored = true },
        },
        clipboard = { sync = "universal" },
        window = { width = vim.g.neotree_width or 30 },
      })
    end,
    keys = {
      M.disable_lazy_keymap("<leader>fe", "Disable Explorer NeoTree (Root Dir)"),
      M.disable_lazy_keymap("<leader>e", "Disable Explorer NeoTree (Root Dir)"),
      M.disable_lazy_keymap("<leader>fE", "Disable Explorer NeoTree (cwd)"),
      M.disable_lazy_keymap("<leader>E", "Disable Explorer NeoTree (cwd)"),
      M.disable_lazy_keymap("<leader>ge", "Disable Git Explorer"),
      M.disable_lazy_keymap("<leader>be", "Disable Buffer Explorer"),
      {
        "<leader>er",
        function()
          require("neo-tree.command").execute({ toggle = true, dir = LazyVim.root() })
        end,
        desc = "Explorer NeoTree (Root Dir)",
      },
      {
        "<leader>ec",
        function()
          require("neo-tree.command").execute({ toggle = true, dir = vim.uv.cwd() })
        end,
        desc = "Explorer NeoTree (cwd)",
      },
      { "<leader>eg", "<cmd>Neotree toggle git_status<cr>", desc = "Explorer For Git" },
      { "<leader>eb", "<cmd>Neotree toggle buffers<cr>", desc = "Explorer For Buffer" },
      {
        "<leader>ee",
        function()
          if vim.bo.filetype == "neo-tree" then
            vim.cmd.wincmd("p")
          else
            require("neo-tree.command").execute({ action = "focus" })
          end
        end,
        desc = "Focus NeoTree / Previous Window",
      },
    },
  },
}
