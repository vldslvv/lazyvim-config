-- Preserve utility panes alongside the native session saved by persistence.nvim.
local M = {}

local function windows(tab)
  local wins = tab and vim.api.nvim_tabpage_list_wins(tab) or vim.api.nvim_list_wins()
  return vim.tbl_filter(function(win)
    return vim.api.nvim_win_get_config(win).relative == ""
  end, wins)
end

local function set_window_buffer(win, buf)
  vim.api.nvim_win_call(win, function()
    vim.cmd.buffer({ args = { tostring(buf) }, bang = true, mods = { noautocmd = true, keepalt = true } })
  end)
end

local function is_dap_buffer(buf)
  local ft = vim.bo[buf].filetype
  return ft == "dap-repl" or ft:match("^dapui_") ~= nil
end

local function save_metadata()
  local state = { version = 1, active_tab = vim.fn.tabpagenr(), tabs = {}, entries = {} }
  for tab_index, tab in ipairs(vim.api.nvim_list_tabpages()) do
    local active = vim.api.nvim_tabpage_get_win(tab)
    local tab_state = vim.api.nvim_win_call(active, function()
      return { resize = vim.fn.winrestcmd(), cmdheight = vim.o.cmdheight }
    end)
    for win_index, win in ipairs(windows(tab)) do
      if win == active then
        tab_state.active_win = win_index
      end
      local buf = vim.api.nvim_win_get_buf(win)
      local ft = vim.bo[buf].filetype
      local entry = { tab = tab_index, win = win_index, kind = ft, name = vim.api.nvim_buf_get_name(buf) }
      if is_dap_buffer(buf) then
        tab_state.dap_windows = tab_state.dap_windows or {}
        table.insert(tab_state.dap_windows, win_index)
      elseif ft == "NeogitStatus" then
        entry.cwd = vim.api.nvim_win_call(win, vim.fn.getcwd)
        state.entries[#state.entries + 1] = entry
      elseif ft == "neo-tree" then
        local tree = vim.api.nvim_win_call(win, function()
          return require("neo-tree.sources.manager").get_state_for_window(win)
        end)
        if tree then
          entry.source = tree.name
          entry.position = tree.current_position
          entry.cwd = tree.path
          state.entries[#state.entries + 1] = entry
        end
      end
    end
    state.tabs[tab_index] = tab_state
  end
  vim.g.WorkspaceSessionState = vim.json.encode(state)
  return state
end

function M.save(save_session)
  -- Direct Persistence saves bypass PersistenceSavePre.
  save_metadata()
  local save_terminals = vim.tbl_contains(vim.opt.sessionoptions:get(), "terminal")
  local hidden = {}
  local replaced = {}
  local placeholder
  local ok, err = pcall(function()
    for _, win in ipairs(windows()) do
      local buf = vim.api.nvim_win_get_buf(win)
      local dap = is_dap_buffer(buf)
      if dap or (not save_terminals and vim.bo[buf].buftype == "terminal") then
        -- Keep slot numbers for pane metadata without saving debugger buffers
        -- or commands for terminals that should not restart.
        if not hidden[buf] then
          hidden[buf] = { bufhidden = vim.bo[buf].bufhidden, relist = dap and vim.bo[buf].buflisted }
          vim.bo[buf].bufhidden = "hide"
          if hidden[buf].relist then
            vim.bo[buf].buflisted = false
          end
        end
        placeholder = placeholder or vim.api.nvim_create_buf(false, false)
        set_window_buffer(win, placeholder)
        replaced[win] = buf
      end
    end
    save_session()
  end)
  for win, buf in pairs(replaced) do
    if vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_buf(win) == placeholder then
      set_window_buffer(win, buf)
    end
  end
  for buf, options in pairs(hidden) do
    vim.bo[buf].bufhidden = options.bufhidden
    if options.relist then
      vim.bo[buf].buflisted = true
    end
  end
  if placeholder then
    vim.api.nvim_buf_delete(placeholder, { force = true })
  end
  if not ok then
    error(err, 0)
  end
end

local function saved_window(tab, index)
  return tab and vim.api.nvim_tabpage_is_valid(tab) and windows(tab)[index] or nil
end

local function has_no_text(buf)
  return vim.api.nvim_buf_line_count(buf) == 1 and vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] == ""
end

local function empty_window(win)
  local buf = vim.api.nvim_win_get_buf(win)
  return vim.api.nvim_buf_get_name(buf) == "" and vim.bo[buf].buftype == "" and has_no_text(buf)
end

local legacy_dap_names = {
  ["DAP Breakpoints"] = true,
  ["DAP Console"] = true,
  ["DAP Scopes"] = true,
  ["DAP Stacks"] = true,
  ["DAP Watches"] = true,
  ["[dap-repl]"] = true,
}

local function remove_dap_windows(state)
  local remaining = 0
  local targets = {}
  for index, tab in ipairs(vim.api.nvim_list_tabpages()) do
    local tab_state = state and state.tabs[index]
    local slots = tab_state and tab_state.dap_windows or {}
    for win_index, win in ipairs(windows(tab)) do
      local buf = vim.api.nvim_win_get_buf(win)
      local name = vim.api.nvim_buf_get_name(buf)
      local basename = vim.fs.basename(name)
      local legacy = (legacy_dap_names[basename] or basename:match("^%[dap%-repl%-%d+%]$"))
        and not (vim.uv or vim.loop).fs_stat(name)
        and has_no_text(buf)
      if is_dap_buffer(buf) or legacy or (vim.tbl_contains(slots, win_index) and empty_window(win)) then
        targets[#targets + 1] = win
      end
      remaining = remaining + 1
    end
  end
  for _, win in ipairs(targets) do
    if remaining == 1 then
      -- Neovim always needs one editing window.
      if not empty_window(win) then
        set_window_buffer(win, vim.api.nvim_create_buf(true, false))
      end
    else
      vim.api.nvim_win_hide(win)
      remaining = remaining - 1
    end
  end
end

local function saved_size(resize, win_index, vertical)
  local command = (vertical and "vert " or "") .. win_index .. "resize"
  return tonumber(("|" .. resize):match("|" .. command .. " (%d+)"))
end

local function restore_missing_editing_splits(state)
  local tabs = vim.api.nvim_list_tabpages()
  local editing_side = { left = "right", right = "left", top = "below", bottom = "above" }
  for _, entry in ipairs(state.entries) do
    local side = entry.kind == "neo-tree" and editing_side[entry.position]
    local tab = tabs[entry.tab]
    local tab_state = state.tabs[entry.tab]
    if side and tab and tab_state and type(tab_state.resize) == "string" then
      local wins = windows(tab)
      -- Older saves dropped terminal splits. Recover a two-pane layout when
      -- the saved tree is the only remaining window in the tab.
      if
        #wins == 1
        and saved_size(tab_state.resize, 2, false)
        and not saved_size(tab_state.resize, 3, false)
        and vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(wins[1])) == entry.name
      then
        vim.api.nvim_open_win(vim.api.nvim_create_buf(false, false), false, { win = wins[1], split = side })
      end
    end
  end
end

local function clear_placeholder_names(state)
  local tabs = vim.api.nvim_list_tabpages()
  for _, entry in ipairs(state.entries) do
    local win = saved_window(tabs[entry.tab], entry.win)
    if win then
      local buf = vim.api.nvim_win_get_buf(win)
      if
        entry.name == vim.api.nvim_buf_get_name(buf)
        and (vim.bo[buf].buftype == "" or vim.bo[buf].buftype == "nofile")
        and vim.b[buf].neo_tree_source == nil
        and has_no_text(buf)
        and not (vim.uv or vim.loop).fs_stat(entry.name)
      then
        -- Clear the native session placeholder before Neogit cleans up old names.
        vim.api.nvim_buf_set_name(buf, "")
        vim.bo[buf].buftype = ""
        vim.bo[buf].filetype = ""
        -- EditorConfig can mark the empty buffer modified on BufFilePost.
        vim.bo[buf].modified = false
        vim.bo[buf].buflisted = false
      end
    end
  end
end

local function warn_unrestored_trees()
  for _, win in ipairs(windows()) do
    local buf = vim.api.nvim_win_get_buf(win)
    local name = vim.api.nvim_buf_get_name(buf)
    if
      vim.fs.basename(name):match("^neo%-tree [%w_]+ %[%d+%]$")
      and vim.b[buf].neo_tree_source == nil
      and not (vim.uv or vim.loop).fs_stat(name)
    then
      vim.notify(
        "Session pane restore: could not restore Neo-tree (missing or incompatible pane metadata). "
          .. "Reopen Neo-tree and save a new session.",
        vim.log.levels.WARN
      )
      return
    end
  end
end

local function restore_neogit(entry, win, buffers)
  local buf = buffers[entry.cwd]
  if not buf then
    vim.api.nvim_set_current_win(win)
    require("neogit").open({ kind = "replace", cwd = entry.cwd, no_expand = true })
    buf = vim.api.nvim_get_current_buf()
    if vim.bo[buf].filetype ~= "NeogitStatus" then
      return
    end
    buffers[entry.cwd] = buf
  else
    vim.api.nvim_win_set_buf(win, buf)
    vim.api.nvim_win_call(win, function()
      vim.cmd.lcd(vim.fn.fnameescape(entry.cwd))
    end)
  end
end

local function restore_tree(entry, win, done)
  require("neo-tree").ensure_config()
  local manager = require("neo-tree.sources.manager")
  vim.api.nvim_set_current_win(win)
  local state = manager.get_state(entry.source, nil, entry.position == "current" and win or nil)
  state.current_position = entry.position
  if entry.position ~= "current" then
    -- Let Neo-tree adopt the saved split instead of creating another sidebar.
    require("neo-tree.ui.windows").get_location(entry.position).winid = win
    -- Adoption skips NuiSplit's window setup. Restore its sizing constraints
    -- so later splits and closes do not equalize the sidebar with file panes.
    vim.wo[win].winfixwidth = true
    vim.wo[win].winfixheight = true
  end
  require("neo-tree.ui.renderer").acquire_window(state)
  -- Navigate in series: filesystem navigation is debounced across all tabs.
  manager.navigate(state, entry.cwd, nil, done, false)
end

local function resize_tree(entry, win, resize)
  local side = entry.position == "left" or entry.position == "right"
  if not side and entry.position ~= "top" and entry.position ~= "bottom" then
    return
  end
  -- winrestcmd stores absolute sizes. On a different screen, resizing the
  -- editing panes can push the tree away from its saved size.
  local size = saved_size(resize, entry.win, side)
  if size then
    local set_size = side and vim.api.nvim_win_set_width or vim.api.nvim_win_set_height
    set_size(win, size)
  end
end

local function restore(state)
  local tabs = vim.api.nvim_list_tabpages()
  local buffers = {}
  local targets = {}
  local selected = {}
  for index, tab_state in ipairs(state.tabs) do
    selected[index] = saved_window(tabs[index], tab_state.active_win)
  end
  for _, entry in ipairs(state.entries) do
    local win = saved_window(tabs[entry.tab], entry.win)
    if win and empty_window(win) then
      targets[#targets + 1] = { entry = entry, win = win }
    end
  end

  local function finish()
    for index, tab_state in ipairs(state.tabs) do
      local win = selected[index]
      if win and vim.api.nvim_win_is_valid(win) then
        vim.api.nvim_set_current_win(win)
        -- Undo Neo-tree equalization using the saved command-line space.
        -- Older sessions assume one row, as reserved when Noice detaches.
        local cmdheight = vim.o.cmdheight
        vim.o.cmdheight = tab_state.cmdheight or 1
        vim.cmd(tab_state.resize)
        -- :resize can change cmdheight. Keep the current UI's statusline row.
        vim.o.cmdheight = cmdheight
      end
    end
    for _, target in ipairs(targets) do
      local entry, win = target.entry, target.win
      if entry.kind == "neo-tree" and vim.api.nvim_win_is_valid(win) then
        vim.api.nvim_win_call(win, function()
          resize_tree(entry, win, state.tabs[entry.tab].resize)
        end)
      end
    end
    local tab, win = tabs[state.active_tab], selected[state.active_tab]
    if win and vim.api.nvim_win_is_valid(win) then
      vim.api.nvim_set_current_win(win)
    elseif tab and vim.api.nvim_tabpage_is_valid(tab) then
      vim.api.nvim_set_current_tabpage(tab)
    end
    -- Keep the original window numbers until the saved pane sizes are applied.
    remove_dap_windows(state)
    warn_unrestored_trees()
  end

  local function next_entry(index)
    local target = targets[index]
    if not target then
      finish()
      return
    end
    local entry, win = target.entry, target.win
    local ok, err = pcall(function()
      if entry.kind == "NeogitStatus" and vim.fn.isdirectory(entry.cwd) == 1 then
        restore_neogit(entry, win, buffers)
      elseif entry.kind == "neo-tree" then
        restore_tree(entry, win, function()
          next_entry(index + 1)
        end)
      end
    end)
    if not ok then
      vim.notify("Session pane restore: " .. tostring(err), vim.log.levels.WARN)
    end
    if not ok or entry.kind ~= "neo-tree" then
      next_entry(index + 1)
    end
  end
  next_entry(1)
end

function M.setup()
  -- Keep slots for nofile panes. Their contents are recreated by the plugins.
  vim.opt.sessionoptions:append({ "blank", "globals", "terminal" })
  local group = vim.api.nvim_create_augroup("WorkspaceSessionRestore", { clear = true })
  local function on(event, callback)
    vim.api.nvim_create_autocmd("User", { group = group, pattern = "Persistence" .. event, callback = callback })
  end

  local min_files
  on("SavePre", function()
    -- A string global is written by :mksession itself, so skipped/failed saves
    -- cannot overwrite metadata belonging to the previous session file.
    local state = save_metadata()
    -- Reconstructible utility panes count as a session even without files.
    -- Keep Persistence's normal threshold for an unused startup screen.
    local config = require("persistence.config").options
    min_files = min_files or config.need
    config.need = #state.entries > 0 and 0 or min_files
  end)
  on("LoadPre", function()
    vim.g.WorkspaceSessionState = nil
    -- Dispose hidden and visible trees before :source can reuse them in file panes.
    local manager = package.loaded["neo-tree.sources.manager"]
    if manager then
      manager.dispose()
    end
    -- Neogit cleanup can close restored tabs if a live status buffer shares their name.
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      if vim.bo[buf].filetype == "NeogitStatus" then
        for _, win in ipairs(vim.fn.win_findbuf(buf)) do
          set_window_buffer(win, vim.api.nvim_create_buf(false, false))
        end
        if vim.api.nvim_buf_is_valid(buf) then
          vim.api.nvim_buf_delete(buf, { force = true })
        end
      end
    end
  end)
  on("LoadPost", function()
    local ok, state = pcall(vim.json.decode, vim.g.WorkspaceSessionState or "")
    if
      not ok
      or type(state) ~= "table"
      or state.version ~= 1
      or type(state.tabs) ~= "table"
      or type(state.entries) ~= "table"
    then
      remove_dap_windows()
      vim.notify(
        "Session pane restore: missing or incompatible pane metadata. Reopen utility panes and save a new session.",
        vim.log.levels.WARN
      )
      return
    end
    restore_missing_editing_splits(state)
    clear_placeholder_names(state)
    -- Run after Neogit's SessionLoadPost cleanup of stale status buffers.
    vim.schedule(function()
      restore(state)
    end)
  end)
end

return M
