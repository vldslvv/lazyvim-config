-- Show one line per failure and leave the full diagnostic available in Trouble.
local function inline_message(diagnostic)
  local message = vim.trim(diagnostic.message)
  -- Python unittest puts the exception at the end of the traceback.
  if vim.startswith(message, "Traceback (most recent call last):") then
    return message:match("[^\r\n]+$")
  end

  -- Rust panics and Tasty failures start with a source location.
  message = message:gsub("^thread [^\r\n]+ panicked at [^\r\n]+:%d+:%d+:%s+", "")
  message = message:gsub("^[^\r\n]+%.hs:%d+:%s+", "")
  message = message:gsub("^(expected: [^\r\n]+)%s+but got: ", "%1, but got: ")

  -- Catch2 puts the reason after the assertion.
  message = message:gsub("^due to a fatal error condition:%s+", "💥 ")
  message = message:gsub("^.-\ndue to unexpected exception with message:%s+", "Threw ")
  message = message:gsub("^.-\nbecause no exception was thrown where one was expected:%s*$", "No exception thrown")
  message = message:gsub("^.-\nwith expansion:%s+", "")
  return message:match("^[^\r\n]+")
end

-- Some adapters (e.g. unittest) provide per-test errors but only a shared run log.
local function fill_missing_output(_, results)
  for _, result in pairs(results) do
    if (not result.short or result.short == "") and result.errors and #result.errors > 0 then
      local messages = vim.tbl_map(function(err)
        return err.message
      end, result.errors)
      result.short = table.concat(messages, "\n\n")
    end
  end
end

return {
  {
    "nvim-neotest/neotest",
    keys = {
      {
        "<leader>to",
        function()
          require("neotest").output.open({ short = true, enter = true, auto_close = true })
        end,
        desc = "Show Nearest Test Output",
      },
    },
    opts = {
      output = { open_on_run = false },
      status = { virtual_text = false },
      consumers = {
        -- Apply this after LazyVim sets its default Neotest formatter.
        test_output = function(client)
          local ns = vim.api.nvim_create_namespace("neotest")
          vim.diagnostic.config({ virtual_text = { format = inline_message } }, ns)

          client.listeners.results = fill_missing_output
        end,
      },
    },
  },
}
