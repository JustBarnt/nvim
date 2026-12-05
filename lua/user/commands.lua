-- User commands. Terminal only: in VSNeo, Visual Studio owns the buffer's text.

--- :[range]IncMatches {pattern}: numbers repeated names, such as copied fields or ids. The first line that matches
--- keeps its text; on each later matching line, every match gets that line's count appended (id, id2, id3...).
--- {pattern} is a Vim regex, as in / and :s ('ignorecase' applies). The whole buffer without a range; one undo step.
vim.api.nvim_create_user_command("IncMatches", function(opts)
  local first = opts.line1 - 1
  local lines = vim.api.nvim_buf_get_lines(0, first, opts.line2, false)
  local count = 0
  -- An invalid pattern makes match() raise a Vim error (E54...): report it, leave the buffer alone.
  local ok, err = pcall(function()
    for i, line in ipairs(lines) do
      if vim.fn.match(line, opts.args) >= 0 then
        count = count + 1
        if count > 1 then
          -- `&` is the whole match: substitute() always treats its pattern and replacement as 'magic'.
          lines[i] = vim.fn.substitute(line, opts.args, "&" .. count, "g")
        end
      end
    end
  end)
  if not ok then
    vim.notify("IncMatches: " .. tostring(err):gsub("^Vim:", ""), vim.log.levels.ERROR)
    return
  end
  if count == 0 then
    vim.notify("IncMatches: no line matches " .. opts.args, vim.log.levels.WARN)
    return
  end
  vim.api.nvim_buf_set_lines(0, first, opts.line2, false, lines)
end, {
  nargs = 1,
  range = "%",
  desc = "Append an incrementing counter to the matches of a pattern, per matching line after the first",
})

-- Schemas for lemminx (lua/utils/xml.lua).
vim.api.nvim_create_user_command("XmlSchemaAdd", function(opts)
  Utils.xml.add(opts.args)
end, {
  nargs = 1,
  complete = "file",
  desc = "Add an XML schema: a folder (used in place), a file (copied) or a URL (downloaded)",
})

vim.api.nvim_create_user_command("XmlSchemas", function()
  Utils.xml.show()
end, { desc = "List the XML schema folders and choose between schemas of one namespace" })
