local splits = require("local_plugins.split_layout")

return {
  "folke/snacks.nvim",
  opts = {
    terminal = {
      win = {
        on_buf = function(term)
          if term.opts.position == "bottom" then
            term.meta.layout = splits.capture()
          end
        end,
        on_win = function(term)
          if term.meta.layout then
            splits.fit_bottom_split(term.meta.layout, term.win)
          end
        end,
        on_close = function(term)
          if term.meta.layout then
            splits.restore_after_close(term.meta.layout)
            term.meta.layout = nil
          end
        end,
      },
    },
  },
}
