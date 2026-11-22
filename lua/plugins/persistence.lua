return {
  {
    "folke/persistence.nvim",
    event = { "BufReadPre", "FileType neo-tree", "FileType NeogitStatus" },
    init = function()
      require("local_plugins.session_restore").setup()
    end,
    config = function(_, opts)
      local persistence = require("persistence")
      local save_session = persistence.save
      persistence.save = function()
        require("local_plugins.session_restore").save(save_session)
      end
      persistence.setup(opts)
    end,
  },
}
