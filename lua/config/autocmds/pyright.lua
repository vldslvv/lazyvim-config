local M = {}
local uv = vim.uv
local settle_ms = 1500
local min_refresh_interval_ms = 5000

local find_package_dirs = [=[
import json
import sys
import sysconfig
from pathlib import Path

if sys.prefix != sys.base_prefix or (Path(sys.prefix) / 'conda-meta').is_dir():
    paths = sysconfig.get_paths()
    print(json.dumps([paths['purelib'], paths['platlib']]))
else:
    print('[]')
]=]

function M.setup()
  local group = vim.api.nvim_create_augroup("workspace_pyright_venv", { clear = true })
  local watches = {}

  local function stop(client_id)
    local watch = watches[client_id]
    if not watch then
      return
    end

    watches[client_id] = nil
    watch.timer:close()
    for _, handle in pairs(watch.dirs) do
      handle:close()
    end
  end

  local function start(client)
    if not client or client.name ~= "pyright" or watches[client.id] then
      return
    end

    local python = vim.tbl_get(client.settings, "python", "pythonPath")
    -- Pyright can inherit the activated shell's Python without an explicit setting.
    if python == nil and (vim.env.VIRTUAL_ENV or vim.env.CONDA_PREFIX) then
      python = vim.fn.exepath("python")
    end
    if type(python) ~= "string" or vim.fn.executable(python) ~= 1 then
      return
    end

    local watch = { timer = assert(uv.new_timer()), dirs = {} }
    watches[client.id] = watch
    local next_refresh = 0
    local notify = vim.schedule_wrap(function()
      if watches[client.id] == watch and not client:is_stopped() then
        -- Reapply the client's settings so Pyright rebuilds its import resolver.
        client:notify("workspace/didChangeConfiguration", { settings = vim.NIL })
      end
    end)
    local function refresh()
      next_refresh = uv.now() + min_refresh_interval_ms
      notify()
    end

    local started = pcall(
      vim.system,
      { python, "-I", "-B", "-c", find_package_dirs },
      { text = true },
      vim.schedule_wrap(function(result)
        if watches[client.id] ~= watch then
          return
        end

        local decoded, dirs = pcall(vim.json.decode, result.stdout)
        if result.code == 0 and decoded and type(dirs) == "table" then
          for _, dir in ipairs(dirs) do
            local path = uv.fs_realpath(dir)
            if path and not watch.dirs[path] then
              local handle = assert(uv.new_fs_event())
              local watching = handle:start(path, {}, function(err)
                if not err and watches[client.id] == watch then
                  local delay = math.max(settle_ms, next_refresh - uv.now())
                  watch.timer:start(delay, 0, refresh)
                end
              end)
              if watching then
                watch.dirs[path] = handle
              else
                handle:close()
              end
            end
          end
        end

        if not next(watch.dirs) then
          stop(client.id)
        end
      end)
    )
    if not started then
      stop(client.id)
    end
  end

  vim.api.nvim_create_autocmd("LspAttach", {
    group = group,
    callback = function(event)
      start(vim.lsp.get_client_by_id(event.data.client_id))
    end,
  })
  vim.api.nvim_create_autocmd("LspDetach", {
    group = group,
    callback = function(event)
      local id = event.data.client_id
      local client = vim.lsp.get_client_by_id(id)
      if not client or client.name ~= "pyright" then
        return
      end

      -- A venv switch can leave pull diagnostics from the old Pyright client visible.
      vim.diagnostic.reset(vim.lsp.diagnostic.get_namespace(id, true, "Pyright"), event.buf)
      if vim.tbl_count(client.attached_buffers) <= 1 then
        stop(id)
      end
    end,
  })

  for _, client in ipairs(vim.lsp.get_clients({ name = "pyright" })) do
    start(client)
  end
end

return M
