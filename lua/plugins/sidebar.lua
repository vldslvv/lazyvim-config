local function close_symbols(tab)
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(tab)) do
    local view = vim.w[win].trouble
    if view and view.mode == "symbols" and view.position == "left" then
      vim.api.nvim_win_close(win, false)
      return true
    end
  end
end

-- Coordinate the two views that share the left sidebar.
return {
  {
    "nvim-neo-tree/neo-tree.nvim",
    opts = function(_, opts)
      opts.event_handlers = opts.event_handlers or {}
      table.insert(opts.event_handlers, {
        event = "neo_tree_window_before_open",
        handler = function(args)
          if args.position == "left" then
            close_symbols(args.tabid)
          end
        end,
      })
    end,
  },
  {
    "folke/trouble.nvim",
    opts = function(_, opts)
      opts.modes = vim.tbl_deep_extend("force", opts.modes or {}, {
        symbols = { win = { position = "left", size = vim.g.neotree_width or 30 } },
      })
    end,
    keys = {
      {
        "<leader>cs",
        function()
          if close_symbols(0) then
            return
          end
          local view = require("trouble").open({ mode = "symbols", new = true })
          -- Keep the explorer when the language server returns no symbols.
          view:wait(function()
            local manager = package.loaded["neo-tree.sources.manager"]
            if manager and view.win:valid() then
              vim.api.nvim_win_call(view.win.win, function()
                manager.close_all("left")
              end)
              vim.api.nvim_win_set_width(view.win.win, view.opts.win.size)
            end
          end)
        end,
        desc = "Symbols (Trouble)",
      },
    },
  },
}
