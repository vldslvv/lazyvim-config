local state_dir = vim.fn.stdpath("state")
local state_file = state_dir .. "/colorscheme"

local function load_colorscheme()
  if vim.fn.filereadable(state_file) == 1 then
    local ok, lines = pcall(vim.fn.readfile, state_file, "", 1)
    local saved = ok and lines[1]
    if
      saved
      and saved ~= ""
      and pcall(vim.cmd.colorscheme, {
        args = { saved },
        magic = { file = false, bar = false },
      })
    then
      return
    end
  end
  vim.cmd.colorscheme(vim.g.default_colorscheme)
end

local function save_colorscheme(name)
  local temporary = state_file .. "." .. vim.fn.getpid() .. ".tmp"
  local ok, err = pcall(function()
    vim.fn.mkdir(state_dir, "p")
    assert(vim.fn.writefile({ name }, temporary) == 0, "write failed")
    assert(vim.fn.rename(temporary, state_file) == 0, "rename failed")
  end)
  if not ok then
    vim.fn.delete(temporary)
    vim.notify("Could not remember colorscheme " .. name .. ": " .. tostring(err), vim.log.levels.WARN)
  end
end

local group_order = { Dark = 1, Light = 2, Auto = 3, Other = 4 }
local tinted_groups = { dark = "Dark", light = "Light" }
local theme_groups = {
  ["catppuccin-frappe"] = "Dark",
  ["catppuccin-macchiato"] = "Dark",
  ["catppuccin-mocha"] = "Dark",
  ["tokyonight-moon"] = "Dark",
  ["tokyonight-night"] = "Dark",
  ["tokyonight-storm"] = "Dark",
  blue = "Dark",
  darkblue = "Dark",
  desert = "Dark",
  elflord = "Dark",
  evening = "Dark",
  habamax = "Dark",
  industry = "Dark",
  koehler = "Dark",
  murphy = "Dark",
  pablo = "Dark",
  ron = "Dark",
  slate = "Dark",
  sorbet = "Dark",
  torte = "Dark",
  unokai = "Dark",
  zaibatsu = "Dark",
  ["catppuccin-latte"] = "Light",
  ["tokyonight-day"] = "Light",
  delek = "Light",
  morning = "Light",
  peachpuff = "Light",
  shine = "Light",
  zellner = "Light",
  catppuccin = "Auto",
  ["catppuccin-nvim"] = "Auto",
  default = "Auto",
  lunaperche = "Auto",
  quiet = "Auto",
  retrobox = "Auto",
  tokyonight = "Auto",
  vim = "Auto",
  wildcharm = "Auto",
}

local function theme_group(name, tinted)
  if tinted and (vim.startswith(name, "base24-") or vim.startswith(name, "tinted8-")) then
    local ok, palette = pcall(dofile, tinted.dir .. "/lua/tinted-nvim/palettes/" .. name .. ".lua")
    if ok and type(palette) == "table" then
      return tinted_groups[palette.variant] or "Other"
    end
  end
  return theme_groups[name] or "Other"
end

local function select_active_theme(picker)
  local active = vim.g.colors_name or "default"
  local index = 0
  for _, entry in ipairs(picker.finder.results) do
    local hidden = vim.iter(picker.file_ignore_patterns or {}):any(function(pattern)
      return entry.value:find(pattern)
    end)
    if not hidden then
      index = index + 1
      if entry.value == active then
        picker.default_selection_index = index
        break
      end
    end
  end

  -- Telescope returns the results cursor to the top after its initial selection.
  if picker.default_selection_index then
    picker:register_completion_callback(function(current)
      if current.default_selection_index then
        current.default_selection_index = nil
        vim.api.nvim_win_set_cursor(current.results_win, { current:get_selection_row() + 1, 0 })
      end
    end)
  end
end

local function group_themes(picker)
  local entries = picker.finder.results
  -- The theme pack can put the active theme below Telescope's default row limit.
  if #entries > picker.max_results then
    local rows = require("telescope.utils").repeated_table(#entries - picker.max_results, "")
    vim.api.nvim_buf_set_lines(picker.results_bufnr, -1, -1, false, rows)
    picker.max_results = #entries
  end
  if not entries[1] or entries[1].theme_group then
    return
  end

  local tinted = require("lazy.core.config").plugins["tinted-nvim"]
  for _, entry in ipairs(entries) do
    local group = theme_group(entry.value, tinted)
    entry.theme_group = group_order[group]
    entry.display = string.format("%s  [%s]", entry.value, group)
  end
  table.sort(entries, function(a, b)
    if a.theme_group == b.theme_group then
      return a.value < b.value
    end
    return a.theme_group < b.theme_group
  end)

  -- Equal scores of 1 preserve finder order. Keep the sorter's match filtering.
  local score = picker.sorter.scoring_function
  picker.sorter.scoring_function = function(...)
    return score(...) == -1 and -1 or 1
  end
  select_active_theme(picker)
end

return {
  {
    "catppuccin/nvim",
    opts = function(_, opts)
      opts.transparent_background = vim.g.transparent_background == true
      opts.custom_highlights = function(colors)
        -- Keep hidden-item counts muted, but easier to read.
        return { NeoTreeMessage = { fg = colors.overlay0, style = { "italic" } } }
      end
    end,
  },

  {
    "vldslvv/LazyVim",
    opts = { colorscheme = load_colorscheme },
  },

  {
    "nvim-telescope/telescope.nvim",
    opts = {
      pickers = {
        colorscheme = {
          file_ignore_patterns = { "^base16%-" },
          sorting_strategy = "ascending",
          selection_strategy = "closest",
          attach_mappings = function(prompt_bufnr, map)
            local actions = require("telescope.actions")
            local state = require("telescope.actions.state")
            group_themes(state.get_current_picker(prompt_bufnr))

            -- Previews also change the colorscheme. Save after confirmation.
            map({ "i", "n" }, "<CR>", function(prompt_bufnr)
              local selection = state.get_selected_entry()
              actions.select_default(prompt_bufnr)
              if selection then
                save_colorscheme(selection.value)
              end
            end, { desc = "Apply and remember colorscheme" })
            return true
          end,
        },
      },
    },
  },
}
