local M = {}
local api = vim.api
local method = "textDocument/hover"
local ns = api.nvim_create_namespace("CppHover")
local latest

-- Follow the declared type, never an unrelated auto inside the initializer.
local function auto_position(buf, range, encoding)
  local node = vim.treesitter.get_node({ bufnr = buf, pos = { range.start_row, range.start_col } })
  while node and node:type() ~= "declaration" and node:type() ~= "for_range_loop" do
    node = node:parent()
  end
  local ty = node and node:field("type")[1]
  if ty and vim.treesitter.get_node_text(ty, buf) == "auto" then
    local row, col = ty:start()
    local line = api.nvim_buf_get_lines(buf, row, row + 1, false)[1]
    return { line = row, character = vim.str_utfindex(line, encoding, col, false) }
  end
end

-- Cached hints use byte columns. Multiple instantiations can disagree.
local function type_hint(buf, client, range)
  local pos = { line = range.end_row, character = range.end_col }
  local hints = vim.lsp.inlay_hint.get({ bufnr = buf, range = { start = pos, ["end"] = pos } })
  local found
  for _, item in ipairs(hints) do
    local hint = item.inlay_hint
    if item.client_id == client.id and hint.kind == 1 then -- LSP InlayHintKind.Type
      local label = hint.label
      if type(label) == "table" then
        label = table.concat(vim.tbl_map(function(part)
          return part.value
        end, label))
      end
      local ty = label:match("^:%s*(.+)")
      if found and ty ~= found then
        return
      end
      found = ty
    end
  end
  return found
end

local function deduced_type(result)
  local markdown = result and result.contents and result.contents.value
  local ty = markdown and markdown:match("```cpp\n([^\n]+)\n```")
  if ty and ty ~= "<dependent type>" and not ty:find("not deduced") and ty ~= "auto" then
    return (ty:gsub("%s+// aka:.*", ""))
  end
end

local function resolve(buf, client, params, declared, current, finish)
  client:request("textDocument/definition", params, function(_, locations)
    if not current() then
      return
    end
    local loc = locations and (locations[1] or locations)
    if not loc or loc.uri ~= params.textDocument.uri or locations[2] then
      return finish()
    end

    local range = vim.range.lsp(buf, loc.range, client.offset_encoding)
    local hint = type_hint(buf, client, range)
    -- A keyword hover alone cannot tell us the full type of e.g. const auto&.
    if declared ~= "auto" then
      return finish(nil, hint)
    end
    local ok, position = pcall(auto_position, buf, range, client.offset_encoding)
    if not ok or not position then
      return finish(nil, hint)
    end
    local keyword = { textDocument = params.textDocument, position = position }
    client:request(method, keyword, function(_, response)
      finish(deduced_type(response), hint)
    end, buf)
  end, buf)
end

local function show(buf, client, result, lines, opts)
  opts.focus_id = method
  local _, float = vim.lsp.util.open_floating_preview(lines, "markdown", opts)
  if result.range then
    local range = vim.range.lsp(buf, result.range, client.offset_encoding)
    vim.hl.range(buf, ns, "LspReferenceTarget", { range.start_row, range.start_col }, { range.end_row, range.end_col })
    api.nvim_create_autocmd("WinClosed", {
      pattern = tostring(float),
      once = true,
      callback = function()
        if api.nvim_buf_is_valid(buf) then
          api.nvim_buf_clear_namespace(buf, ns, 0, -1)
        end
      end,
    })
  end
end

function M.hover(opts)
  local buf, win = api.nvim_get_current_buf(), api.nvim_get_current_win()
  local clients = vim.lsp.get_clients({ bufnr = buf, method = method })
  local client = clients[1]
  if #clients ~= 1 or client.name ~= "clangd" or vim.b[buf].lsp_floating_preview then
    return vim.lsp.buf.hover(opts)
  end

  local cursor, tick = api.nvim_win_get_cursor(win), api.nvim_buf_get_changedtick(buf)
  local params = vim.lsp.util.make_position_params(win, client.offset_encoding)
  latest = params
  local function current()
    return latest == params
      and vim.g.cpp_smart_hover
      and api.nvim_get_current_win() == win
      and api.nvim_get_current_buf() == buf
      and api.nvim_buf_get_changedtick(buf) == tick
      and vim.deep_equal(cursor, api.nvim_win_get_cursor(win))
      and vim.fn.mode() == "n"
  end

  client:request(method, params, function(_, result)
    if not current() then
      return
    end
    if not result or not result.contents or result.contents.kind ~= "markdown" then
      return vim.lsp.buf.hover(opts)
    end
    local lines = vim.lsp.util.convert_input_to_markdown_lines(result.contents)
    local function finish(ty, hint)
      if not current() then
        return
      end
      latest = nil
      if ty then
        lines[#lines] = "Type: `" .. ty .. "` (inferred from `auto`)"
      elseif hint then
        table.insert(lines, "")
        table.insert(lines, "Inlay hint: `" .. hint .. "`")
      end
      show(buf, client, result, lines, opts)
    end
    local declared = lines[#lines] and lines[#lines]:match("^Type: `([^`]+)`$")
    if lines[1] ~= "### variable" or not declared or not declared:find("%f[%w]auto%f[%W]") then
      return finish()
    end

    -- Never hold the original documentation indefinitely for supplemental requests.
    vim.defer_fn(finish, 500)
    resolve(buf, client, params, declared, current, finish)
  end, buf)
end

return M
