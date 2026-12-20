local M = {}
local api = vim.api
local splits = require("local_plugins.split_layout")

function M.visible(tab)
  if not package.loaded.dapui then
    return false
  end
  for _, win in ipairs(api.nvim_tabpage_list_wins(tab)) do
    local ft = vim.bo[api.nvim_win_get_buf(win)].filetype
    if (ft:match("^dapui_") or ft == "dap-repl") and api.nvim_win_get_config(win).relative == "" then
      return true
    end
  end
  return false
end

local function remember()
  if not M.visible(0) then
    vim.t.dap_resize = nil
    return
  end
  vim.t.dap_resize = splits.capture(vim.t.dap_resize)
end

function M.setup()
  local group = api.nvim_create_augroup("dap_resize", { clear = true })
  api.nvim_create_autocmd("WinResized", { group = group, callback = remember })
  api.nvim_create_autocmd("BufWinEnter", {
    group = group,
    callback = function()
      if package.loaded.dapui then
        vim.schedule(remember)
      end
    end,
  })
  api.nvim_create_autocmd("VimResized", {
    group = group,
    callback = function()
      for _, tab in ipairs(api.nvim_list_tabpages()) do
        local saved = vim.t[tab].dap_resize
        if saved then
          vim.t[tab].dap_resize = splits.restore(saved)
        end
      end
    end,
  })
end

return M
