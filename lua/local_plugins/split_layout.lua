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
      min_height = math.max(1, vim.o.winminheight),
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
  frame.flexible_count = 0
  frame.flexible_min = 0
  frame.min_height = kind == "col" and #children - 1 or 0
  local smallest, largest = math.huge, 0
  for _, child in ipairs(frame.children) do
    -- If every sibling is fixed, share the panel's space proportionally.
    child.flexible = frame.fixed[kind] or not child.fixed[kind]
    if kind == "col" then
      frame.min_height = frame.min_height + (child.flexible and child.min_height or child.size)
    else
      frame.min_height = math.max(frame.min_height, child.min_height)
    end
    if child.flexible then
      child.minimum = kind == "col" and child.min_height or math.max(1, vim.o.winminwidth)
      frame.flexible_min = frame.flexible_min + child.minimum
      frame.flexible_count = frame.flexible_count + 1
      smallest, largest = math.min(smallest, child.size), math.max(largest, child.size)
      frame.flexible_space = frame.flexible_space + child.size
    else
      frame.fixed_space = frame.fixed_space + child.size
    end
  end
  frame.equal = largest - smallest <= 1
  return frame
end

local function resize(frame)
  if not frame.children then
    return
  end
  local axis = axes[frame.kind]
  local available = span(frame, axis) - (#frame.children - 1) - frame.fixed_space
  -- A one-cell difference can be the remainder of an equal split.
  local equal = frame.equal and available < frame.flexible_space
  local total = equal and frame.flexible_count or frame.flexible_space
  local remaining = frame.flexible_min
  local weight, allocated = 0, 0
  -- Moving each internal separator leaves the remaining cells to the last child.
  for i = 1, #frame.children - 1 do
    local child = frame.children[i]
    local size = child.size
    if child.flexible then
      remaining = remaining - child.minimum
      weight = weight + (equal and 1 or child.size)
      local target = math.floor(available * weight / math.max(1, total) + 0.5)
      target = math.max(allocated + child.minimum, math.min(target, available - remaining))
      size = target - allocated
      allocated = target
    end
    local delta = size - span(child, axis)
    if delta ~= 0 then
      axis.move(child.last, delta)
    end
  end
  for _, child in ipairs(frame.children) do
    resize(child)
  end
end

local function bottom_margin(frame)
  return vim.o.lines - api.nvim_win_get_position(frame.last)[1] - api.nvim_win_get_height(frame.last)
end

-- Keep the original weights across successive one-cell resizes. A manual
-- divider adjustment changes the size signature and starts a new snapshot.
function M.capture(previous)
  local tree = vim.fn.winlayout()
  local sizes = vim.fn.winrestcmd()
  if previous and previous.sizes == sizes and vim.deep_equal(previous.tree, tree) then
    return previous
  end
  local frame = snapshot(tree)
  return {
    tab = api.nvim_get_current_tabpage(),
    tree = tree,
    sizes = sizes,
    frame = frame,
    margin = bottom_margin(frame),
  }
end

-- Only restore the same windows in the same arrangement, even across tabs.
function M.restore(saved)
  if not api.nvim_tabpage_is_valid(saved.tab) then
    return
  end
  local tree = vim.fn.winlayout(api.nvim_tabpage_get_number(saved.tab))
  if not vim.deep_equal(saved.tree, tree) then
    return
  end
  api.nvim_win_call(api.nvim_tabpage_get_win(saved.tab), function()
    -- Closing below a fixed panel can leave a row unused with cmdheight=0.
    local gap = bottom_margin(saved.frame) - saved.margin
    if saved.open_tree and gap > 0 and vim.o.cmdheight == 0 then
      api.nvim_win_call(saved.frame.last, function()
        vim.fn.win_move_statusline(vim.fn.winnr("k"), gap)
      end)
    end
    resize(saved.frame)
    saved.sizes = vim.fn.winrestcmd()
  end)
  return saved
end

-- Fit a newly opened bottom split around the original windows' minimum sizes.
function M.fit_bottom_split(saved, win)
  local frame = saved.frame
  local shortage = frame.min_height - span(frame, axes.col)
  if shortage > 0 then
    local minimum = vim.wo[win].winbar == "" and 1 or 2
    api.nvim_win_set_height(win, math.max(minimum, api.nvim_win_get_height(win) - shortage))
  end
  resize(frame)
  saved.open_tree = vim.fn.winlayout()
  saved.open_frame = snapshot(saved.tree)
end

-- Call before the split closes, while any manual adjustments are still visible.
function M.restore_after_close(saved)
  if not vim.deep_equal(saved.open_tree, vim.fn.winlayout()) then
    return
  end
  local current = snapshot(saved.tree)
  if not vim.deep_equal(current, saved.open_frame) then
    saved.frame = current
  end
  vim.schedule(function()
    M.restore(saved)
  end)
end

return M
