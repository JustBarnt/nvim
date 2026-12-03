-- Keeps the quickfix window's cursor in place when a task finishes. on_output_quickfix tails output into quickfix
-- while the task runs, then replaces the whole list on completion to parse multi-line errors again. Replacing a list
-- moves its window back to the first entry. Overseer finds this file as component "user.qf_keep_cursor" through
-- require("overseer.component.<name>").
--
-- The position is recorded as output arrives, not only in on_exit: on_exit_set_status finalizes the task (and the
-- list is replaced) inside the on_exit dispatch, possibly before this component's on_exit runs.

---@return integer? winid the quickfix window in this tab
local function qf_win()
  local winid = vim.fn.getqflist({ winid = 0 }).winid
  return winid ~= 0 and vim.api.nvim_win_is_valid(winid) and winid or nil
end

---@type overseer.ComponentFileDefinition
return {
  desc = "Keep the quickfix cursor where it was when the task finishes",
  constructor = function()
    ---@type { line: integer, at_bottom: boolean }?
    local saved

    local function remember()
      local winid = qf_win()
      if winid then
        local line = vim.api.nvim_win_get_cursor(winid)[1]
        saved = { line = line, at_bottom = line == vim.api.nvim_buf_line_count(vim.api.nvim_win_get_buf(winid)) }
      end
    end

    return {
      on_reset = function()
        saved = nil
      end,
      on_output_lines = remember,
      on_exit = remember,
      on_complete = function()
        local winid = qf_win()
        if not (winid and saved) then
          return
        end
        local last = vim.api.nvim_buf_line_count(vim.api.nvim_win_get_buf(winid))
        vim.api.nvim_win_set_cursor(winid, { saved.at_bottom and last or math.min(saved.line, last), 0 })
      end,
    }
  end,
}
