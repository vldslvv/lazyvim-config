local M = {}
local api = vim.api

local axes = {
  row = { index = 2, size = api.nvim_win_get_width, move = vim.fn.win_move_separator },
  col = { index = 1, size = api.nvim_win_get_height, move = vim.fn.win_move_statusline },
}

-- A split can itself contain splits. Its opposite corners give the full span.
local function span(frame, axis)
  local start = api.nvim_win_get_position(frame.first)[axis.index]
  local finish = api.nvim_win_get_position(frame.last)[axis.index] + axis.size(frame.last)
  return finish - start
end

local function snapshot(layout)
  local kind, children = unpack(layout)
  if kind == "leaf" then
    return {
      first = children,
      last = children,
      fixed = { row = vim.wo[children].winfixwidth, col = vim.wo[children].winfixheight },
    }
  end
  local frame = { kind = kind, children = {}, fixed = { row = true, col = true } }
  for _, entry in ipairs(children) do
    local child = snapshot(entry)
    child.size = span(child, axes[kind])
    table.insert(frame.children, child)
    frame.fixed.row = frame.fixed.row and child.fixed.row
    frame.fixed.col = frame.fixed.col and child.fixed.col
  end
  frame.first = frame.children[1].first
  frame.last = frame.children[#children].last
  frame.fixed_space = 0
  frame.flexible_space = 0
  for _, child in ipairs(frame.children) do
    -- All elements within a DAP panel have winfixwidth and winfixheight.
    -- If every sibling is fixed, share the panel's space proportionally.
    child.flexible = frame.fixed[kind] or not child.fixed[kind]
    if child.flexible then
      frame.flexible_space = frame.flexible_space + child.size
    else
      frame.fixed_space = frame.fixed_space + child.size
    end
  end
  return frame
end

local function restore(frame)
  if not frame.children then
    return
  end
  local axis = axes[frame.kind]
  local available = span(frame, axis) - (#frame.children - 1) - frame.fixed_space
  local weight, allocated = 0, 0
  -- Moving each internal separator leaves the remaining cells to the last child.
  for i = 1, #frame.children - 1 do
    local child = frame.children[i]
    local size = child.size
    if child.flexible then
      weight = weight + child.size
      local target = math.floor(available * weight / math.max(1, frame.flexible_space) + 0.5)
      size = target - allocated
      allocated = target
    end
    local delta = size - span(child, axis)
    if delta ~= 0 then
      axis.move(child.last, delta)
    end
  end
  for _, child in ipairs(frame.children) do
    restore(child)
  end
end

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
  local layout = vim.fn.winlayout()
  local sizes = vim.fn.winrestcmd()
  local previous = vim.t.dap_resize
  if previous and previous.sizes == sizes and vim.deep_equal(previous.layout, layout) then
    return
  end
  vim.t.dap_resize = { layout = layout, frame = snapshot(layout), sizes = sizes }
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
        if saved and vim.deep_equal(saved.layout, vim.fn.winlayout(api.nvim_tabpage_get_number(tab))) then
          api.nvim_win_call(api.nvim_tabpage_get_win(tab), function()
            restore(saved.frame)
            -- Keep the original weights across successive one-cell resize events.
            saved.sizes = vim.fn.winrestcmd()
            vim.t[tab].dap_resize = saved
          end)
        end
      end
    end,
  })
end

return M
