--- Turns bare issue keys in Markdown into links. The project keys and the base URL name a workplace, so they come from
--- `jira.local.json` in the config's root, which git ignores:
--- `{ "base_url": "https://jira.example.com", "projects": ["BUG"] }`. `vim.g.jira_config` names another file.
---@class utils.jira
local M = {}

-- The nodes a key is left alone in, by parser.
local skip = {
  markdown = [[
    [(fenced_code_block) (indented_code_block) (link_reference_definition) (html_block)
     (minus_metadata) (plus_metadata)] @skip
  ]],
  markdown_inline = [[
    [(code_span) (inline_link) (full_reference_link) (collapsed_reference_link) (shortcut_link) (image)
     (uri_autolink) (email_autolink) (html_tag)] @skip
  ]],
}

--- The settings file's contents, read on each use so an edit to it counts at once.
---@return { base_url: string, projects: string[] }? config nil without a local file, or with one that can't be used
local function config()
  local path = vim.g.jira_config or vim.api.nvim_get_runtime_file("jira.local.json", false)[1]
  if not path or not vim.uv.fs_stat(path) then
    return
  end
  local ok, data = pcall(function()
    return vim.json.decode(table.concat(vim.fn.readfile(path), "\n"))
  end)
  if not ok or type(data) ~= "table" or type(data.base_url) ~= "string" or type(data.projects) ~= "table" then
    vim.notify(("Jira links: %s needs a base_url string and a projects list"):format(path), vim.log.levels.WARN)
    return
  end
  return { base_url = (data.base_url:gsub("/+$", "")), projects = data.projects }
end

--- The ranges of the lines `first` to `last` where Markdown holds code, a link, HTML or frontmatter. Read from the
--- two Markdown trees only: a language injected into a code block has no code block among its parents.
---@param buf integer
---@param first integer
---@param last integer
---@return integer[][]? ranges `{ start_row, start_col, end_row, end_col }`, nil without a parser
local function skip_ranges(buf, first, last)
  local parser = vim.treesitter.get_parser(buf, "markdown", { error = false })
  if not parser then
    return
  end
  parser:parse(true)
  local ranges = {}
  parser:for_each_tree(function(tree, language)
    local source = skip[language:lang()]
    if not source then
      return
    end
    local query = vim.treesitter.query.parse(language:lang(), source)
    for _, node in query:iter_captures(tree:root(), buf, first - 1, last) do
      table.insert(ranges, { node:range() })
    end
  end)
  return ranges
end

--- True when the byte at `row`, `col` lies in one of `ranges`.
---@param ranges integer[][]
---@param row integer 0-based
---@param col integer 0-based byte
local function inside(ranges, row, col)
  return vim.iter(ranges):any(function(r)
    local after_start = row > r[1] or (row == r[1] and col >= r[2])
    local before_end = row < r[3] or (row == r[3] and col < r[4])
    return after_start and before_end
  end)
end

--- True when the key at bytes `s` to `e` is a word of its own, not a part of a name, a path or a URL. A bare URL has
--- no Treesitter node, so it is told apart by its text.
---@param line string
---@param s integer
---@param e integer
local function stands_alone(line, s, e)
  if line:sub(s - 1, s - 1):match("[%w_%-/\\]") or line:match("^[%w_%-/\\]", e + 1) or line:match("^%.%w", e + 1) then
    return false
  end
  local word = line:sub(1, s - 1):match("%S*$") .. line:sub(s, e) .. line:match("^%S*", e + 1)
  return not (word:find("://", 1, true) or word:match("^%p*www%."))
end

--- Wraps each bare key of the configured projects in lines `first` to `last` (1-based, inclusive) as
--- `[KEY](<base_url>/browse/KEY)`. The links are one undo step of their own.
---@param buf integer
---@param first integer
---@param last integer
function M.link(buf, first, last)
  local conf = config()
  if not conf then
    return
  end
  local ranges = skip_ranges(buf, first, last)
  if not ranges then
    return
  end

  local found = {} ---@type { row: integer, s: integer, e: integer, key: string }[]
  for i, line in ipairs(vim.api.nvim_buf_get_lines(buf, first - 1, last, false)) do
    local row = first + i - 2
    for _, project in ipairs(conf.projects) do
      local pattern = vim.pesc(project) .. "%-%d+"
      local s, e = line:find(pattern)
      while s do
        if stands_alone(line, s, e) and not inside(ranges, row, s - 1) then
          table.insert(found, { row = row, s = s, e = e, key = line:sub(s, e) })
        end
        s, e = line:find(pattern, e + 1)
      end
    end
  end
  if #found == 0 then
    return
  end
  -- Last first, so the columns still to be edited don't move.
  table.sort(found, function(a, b)
    return a.row > b.row or (a.row == b.row and a.s > b.s)
  end)

  vim.api.nvim_buf_call(buf, function()
    -- `:h undo-break`: without it the links join the insert's undo block, and `u` takes the typing with them.
    vim.cmd("let &l:undolevels = &l:undolevels")
    for _, key in ipairs(found) do
      -- Two insertions rather than one replacement, so a cursor on the key stays on its character.
      local suffix = ("](%s/browse/%s)"):format(conf.base_url, key.key)
      vim.api.nvim_buf_set_text(buf, key.row, key.e, key.row, key.e, { suffix })
      vim.api.nvim_buf_set_text(buf, key.row, key.s - 1, key.row, key.s - 1, { "[" })
    end
  end)
end

return M
