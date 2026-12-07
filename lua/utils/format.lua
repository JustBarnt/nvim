-- :FormatAs [filetype] and grF: format the selected lines as another filetype, for example XML or JSON inside a log
-- file. Works with any formatter, whether or not it supports ranges: the lines are formatted on their own, in a
-- scratch buffer of the chosen filetype, and the result replaces the selection.

---@class utils.format
local M = {}

--- Filetypes that have a formatter in conform's formatters_by_ft, sorted. These are the choices :FormatAs offers.
---@return string[]
function M.filetypes()
  local fts = vim.tbl_filter(function(ft)
    return ft ~= "*" and ft ~= "_"
  end, vim.tbl_keys(require("conform").formatters_by_ft))
  table.sort(fts)
  return fts
end

--- Formats lines as a filetype, in a scratch buffer that is deleted afterwards.
---@param lines string[]
---@param ft string
---@return string[]? formatted, string? err
function M.format_lines(lines, ft)
  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  -- Without FileType events: they would start language servers and Treesitter on a throwaway buffer. conform
  -- reads only the option.
  local eventignore = vim.o.eventignore
  vim.o.eventignore = "FileType"
  vim.bo[buf].filetype = ft
  vim.o.eventignore = eventignore

  local err
  -- Synchronous, so the callback has run when format() returns (conform/init.lua runs format_sync then cb).
  -- quiet: format_range reports the error itself, naming the filetype; conform would report it a second time.
  local opts = { bufnr = buf, async = false, timeout_ms = 5000, lsp_format = "never", quiet = true }
  require("conform").format(opts, function(e)
    err = e
  end)
  local formatted = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  vim.api.nvim_buf_delete(buf, { force = true })
  if err then
    return nil, tostring(err)
  end
  return formatted
end

--- Formats lines line1..line2 (1-based, inclusive) of the current buffer as ft. One undo step; on a formatter error
--- the lines are left as they were.
---@param ft string
---@param line1 integer
---@param line2 integer
function M.format_range(ft, line1, line2)
  local lines = vim.api.nvim_buf_get_lines(0, line1 - 1, line2, false)
  local formatted, err = M.format_lines(lines, ft)
  if not formatted then
    vim.notify(("FormatAs %s: %s"):format(ft, err), vim.log.levels.ERROR)
    return
  end
  vim.api.nvim_buf_set_lines(0, line1 - 1, line2, false, formatted)
end

--- :FormatAs {filetype}, over a range: formats the lines as another language (JSON inside a log, SQL in a string).
--- Without an argument it asks which, from the filetypes conform has formatters for.
function M.setup()
  vim.api.nvim_create_user_command("FormatAs", function(opts)
    local line1, line2 = opts.line1, opts.line2
    if opts.args ~= "" then
      return M.format_range(opts.args, line1, line2)
    end
    vim.ui.select(M.filetypes(), { prompt = "Format selection as" }, function(ft)
      if ft then
        M.format_range(ft, line1, line2)
      end
    end)
  end, {
    nargs = "?",
    range = true,
    complete = function(arglead)
      return vim.tbl_filter(function(ft)
        return vim.startswith(ft, arglead)
      end, M.filetypes())
    end,
    desc = "Format the selected lines as a filetype",
  })
end

return M
