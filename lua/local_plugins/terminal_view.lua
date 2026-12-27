local M = {}
local api = vim.api
local pending = {}

-- Visiting or replacing the pane supersedes its saved view.
api.nvim_create_autocmd({ "WinEnter", "BufWinEnter", "WinClosed" }, {
  group = api.nvim_create_augroup("workspace_terminal_views", { clear = true }),
  callback = function(event)
    local win = event.event == "WinClosed" and tonumber(event.match) or api.nvim_get_current_win()
    pending[win] = nil
  end,
})

local function matches(view, info, top, offset)
  local lines = api.nvim_buf_get_lines(view.buf, top - 1, top - 1 + info.height, false)
  -- A change in gutter width can reflow the footer. The input row is
  -- still a useful anchor when the text on it hasn't changed.
  if info.width - info.textoff ~= view.width then
    local row = view.row - offset + 1
    local text = (lines[row] or ""):gsub("%s+$", "")
    return text ~= "" and text == (view.lines[view.row + 1] or ""):gsub("%s+$", "")
  end
  for i = 1, info.height do
    -- A terminal may drop blank rows after the prompt on resize.
    if (lines[i] or "") ~= (view.lines[offset + i] or "") then
      return false
    end
  end
  return true
end

local function restore(win, view)
  local info = vim.fn.getwininfo(win)[1]
  if not info or info.bufnr ~= view.buf or api.nvim_get_current_win() == win then
    return false
  end
  local count = api.nvim_buf_line_count(view.buf)
  if count > view.count or (view.closed and info.height ~= view.height) then
    return false
  end
  -- Keep the bottom of a live terminal visible while the editor is shorter.
  -- A pane scrolled into history keeps Neovim's normal split behavior.
  local offset = view.height - info.height
  if offset < 0 or offset > view.row or (offset > 0 and view.top + view.height - 1 ~= view.count) then
    return true
  end
  local top = view.top + offset
  if not matches(view, info, top, offset) then
    -- A full redraw can discard scrollback and renumber the same screen.
    local bottom = math.max(1, count - info.height + 1)
    if bottom == top or not matches(view, info, bottom, offset) then
      return true
    end
    top = bottom
  end
  local line = top + view.row - offset
  local cursor = api.nvim_win_get_cursor(win)
  if info.topline ~= top or cursor[1] ~= line or cursor[2] ~= view.col then
    api.nvim_win_call(win, function()
      vim.fn.winrestview({ topline = top, lnum = line, col = view.col })
    end)
  end
  return true
end

local function watch(win, view)
  local scheduled = false
  api.nvim_buf_attach(view.buf, false, {
    on_lines = function()
      if pending[win] ~= view then
        return true
      end
      -- Coalesce the line changes within each redraw. A program can replace
      -- its entire scrollback after Neovim's own resize refresh.
      if not scheduled then
        scheduled = true
        vim.schedule(function()
          scheduled = false
          if pending[win] == view and not restore(win, view) then
            pending[win] = nil
          end
        end)
      end
    end,
  })
end

function M.capture()
  local views = {}
  for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
    local buf = api.nvim_win_get_buf(win)
    if vim.bo[buf].buftype == "terminal" and api.nvim_win_get_config(win).relative == "" then
      local info = vim.fn.getwininfo(win)[1]
      local cursor = api.nvim_win_get_cursor(win)
      local view = {
        buf = buf,
        height = info.height,
        width = info.width - info.textoff,
        top = info.topline,
        count = api.nvim_buf_line_count(buf),
        row = cursor[1] - info.topline,
        col = cursor[2],
        lines = api.nvim_buf_get_lines(buf, info.topline - 1, info.topline - 1 + info.height, false),
      }
      views[win] = view
      pending[win] = view
      watch(win, view)
    end
  end
  return views
end

function M.restore_after_close(views)
  for _, view in pairs(views) do
    view.closed = true
  end
end

return M
