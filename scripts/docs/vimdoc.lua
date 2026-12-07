-- Markdown to Neovim help (vimdoc) for this config's docs (docs/*.md -> doc/config-*.txt). Converts the subset of
-- Markdown the pages use and fails, naming the page and line, on anything else: a construct it doesn't know would
-- otherwise come out wrong in :help without anyone noticing.
-- Spec: https://claude.ai/artifact/TG7g31GxVVXJVKjhER4XPu (The generator)
--
-- Tags use GitHub's heading slugs, so a Markdown link to `page.md#heading` and the :help link `|config-page-heading|`
-- name the same place: every link converts without a lookup table, and step 2's check can find broken ones by
-- comparing the links one page makes with the tags the others define.

local M = {}

-- Help lines wrap here; Neovim's own help uses 78.
M.width = 78
-- Every tag starts with this, so none clashes with Neovim's or a plugin's.
M.prefix = "config"

--- GitHub's anchor for a heading: lower case, punctuation dropped (but - and _), spaces to -.
---@param text string
---@return string
function M.slug(text)
  local s = text:lower():gsub("`", "")
  s = s:gsub("[^%w%s%-_]", ""):gsub("%s", "-")
  return s
end

--- The tag of a page, or of a heading in it.
---@param page string "solution-view", or "index" for README
---@param heading? string the heading's text
---@return string
function M.tag(page, heading)
  local tag = M.prefix .. "-" .. page
  if heading then
    tag = tag .. "-" .. M.slug(heading)
  end
  return tag
end

--- The page a Markdown file is: its path under docs/ without .md, folders dropped, README as "index".
---@param path string "solution-view.md", "features/xml.md", "README.md"
---@return string
function M.page_of(path)
  local name = vim.fs.basename(path):gsub("%.md$", "")
  if name == "README" then
    return "index"
  end
  -- The code reference (docs/api/) shares module names with the feature pages (api/xml.md, features/xml.md).
  if ("/" .. path:gsub("\\", "/")):find("/api/[^/]+$") then
    return "api-" .. name
  end
  return name
end

---@class docs.vimdoc.Result
---@field lines string[] the help file
---@field tags string[] the tags it defines
---@field links { tag: string, line: integer }[] the help links it makes, with the Markdown line they came from

---@class docs.vimdoc.Context
---@field page string
---@field file string for errors
---@field links { tag: string, line: integer }[]

---@param ctx docs.vimdoc.Context
---@param line integer
---@param message string
local function fail(ctx, line, message)
  error(("%s:%d: %s"):format(ctx.file, line, message), 0)
end

--- Inline Markdown to help text: `code` stays (help draws it as code), **bold** and *emphasis* lose their markers,
--- links become help links or "text (url)".
---@param ctx docs.vimdoc.Context
---@param text string
---@param line integer
---@return string
local function inline(ctx, text, line)
  -- Code spans first, kept out of the other rules: `**x**`, `[a](b)` or `<leader>` inside code is literal.
  local spans = {}
  text = text:gsub("(`+)(.-)%1", function(ticks, body)
    table.insert(spans, ticks .. body .. ticks)
    return "\0" .. #spans .. "\0"
  end)
  -- Backslash escapes, as Markdown has them: \< \* \_ \[ \] \| stand for the character itself (code comments
  -- quoted in the code reference hold <CR>, *proj and the like, which would read as HTML or emphasis).
  local escaped = {}
  text = text:gsub("\\([<*_%[%]|`])", function(ch)
    table.insert(escaped, ch)
    return "\1" .. #escaped .. "\1"
  end)
  if text:find("<%a") or text:find("!%[") then
    fail(ctx, line, "HTML and images aren't supported in docs: " .. text)
  end
  text = text:gsub("%[([^%]]-)%]%(([^)]-)%)", function(label, target)
    if target:match("^%a[%w+.-]*://") then
      return label .. " (" .. target .. ")"
    end
    local file, anchor = target:match("^([^#]*)#?(.*)$")
    local page = file == "" and ctx.page or M.page_of(file)
    local tag = M.prefix .. "-" .. page .. (anchor ~= "" and ("-" .. anchor) or "")
    table.insert(ctx.links, { tag = tag, line = line })
    return label .. " |" .. tag .. "|"
  end)
  text = text:gsub("%*%*(.-)%*%*", "%1"):gsub("__(.-)__", "%1")
  text = text:gsub("(%s)%*([^%s*][^*]-)%*", "%1%2"):gsub("^%*([^%s*][^*]-)%*", "%1")
  text = text:gsub("\1(%d+)\1", function(i)
    return escaped[tonumber(i)]
  end)
  text = text:gsub("%z(%d+)%z", function(i)
    -- Inside code, \| is GitHub's way to keep | in a table cell; :help shows the bar alone.
    return (spans[tonumber(i)]:gsub("\\|", "|"))
  end)
  return text
end

--- Words wrapped to `width`, the first line after `first` and the rest after `rest` (a hanging indent).
---@param text string
---@param width integer
---@param first? string
---@param rest? string
---@return string[]
local function wrap(text, width, first, rest)
  first, rest = first or "", rest or ""
  -- A code span wraps as one word: help draws `...` as code only when both backticks are on one line. Its spaces
  -- become \1 for the split, and come back below.
  text = text:gsub("`[^`]*`", function(span)
    return (span:gsub(" ", "\1"))
  end)
  local lines, current = {}, first
  local fresh = true
  for word in text:gmatch("%S+") do
    local candidate = fresh and (current .. word) or (current .. " " .. word)
    if not fresh and vim.fn.strdisplaywidth(candidate) > width then
      table.insert(lines, current)
      current = rest .. word
    else
      current = candidate
    end
    fresh = false
  end
  table.insert(lines, current)
  return vim.tbl_map(function(l)
    return (l:gsub("\1", " "))
  end, lines)
end

--- A heading line: the text left, its tag at the right margin (one line when they fit, else two).
---@param text string
---@param tag string
---@return string[]
local function heading_lines(text, tag)
  local marked = "*" .. tag .. "*"
  local gap = M.width - vim.fn.strdisplaywidth(text) - #marked
  if gap >= 2 then
    return { text .. (" "):rep(gap) .. marked }
  end
  return { (" "):rep(M.width - #marked) .. marked, text }
end

--- A Markdown table's cells, split on unescaped |, outer bars dropped. `|` inside a code span stays in its cell.
---@param row string
---@return string[]
local function split_row(row)
  row = vim.trim(row):gsub("^|", ""):gsub("|$", "")
  local cells, current, in_code = {}, {}, false
  local prev = ""
  for ch in row:gmatch(".") do
    if ch == "`" then
      in_code = not in_code
    end
    -- \| (GitHub's escape, needed even inside code in a table) stays in its cell; inline() drops the backslash.
    if ch == "|" and not in_code and prev ~= "\\" then
      table.insert(cells, vim.trim(table.concat(current)))
      current = {}
    else
      table.insert(current, ch)
    end
    prev = ch
  end
  table.insert(cells, vim.trim(table.concat(current)))
  return cells
end

--- Column widths that fit `total`: each column's natural width, the widest shrunk first, none below `min`.
---@param natural integer[]
---@param total integer
---@param min integer
---@return integer[]
local function fit_widths(natural, total, min)
  local widths = vim.deepcopy(natural)
  local function sum()
    local s = 0
    for _, w in ipairs(widths) do
      s = s + w
    end
    return s
  end
  while sum() > total do
    local widest, at = 0, nil
    for i, w in ipairs(widths) do
      if w > widest and w > min then
        widest, at = w, i
      end
    end
    if not at then
      break
    end
    widths[at] = widths[at] - 1
  end
  return widths
end

--- A table as help text: columns padded, cells wrapped when the table is wider than the page, a rule under the header.
---@param ctx docs.vimdoc.Context
---@param rows string[] the Markdown lines, separator included
---@param first_line integer
---@return string[]
local function table_lines(ctx, rows, first_line)
  local cells = {}
  for i, row in ipairs(rows) do
    if i ~= 2 then
      local parsed = vim.tbl_map(function(c)
        return inline(ctx, c, first_line + i - 1)
      end, split_row(row))
      table.insert(cells, parsed)
    end
  end
  local columns = #cells[1]
  for i, row in ipairs(cells) do
    if #row ~= columns then
      fail(ctx, first_line + (i == 1 and 0 or i), ("table row has %d cells, the header %d"):format(#row, columns))
    end
  end
  local gap = 2
  local natural = {}
  for c = 1, columns do
    natural[c] = 1
    for _, row in ipairs(cells) do
      natural[c] = math.max(natural[c], vim.fn.strdisplaywidth(row[c]))
    end
  end
  local widths = fit_widths(natural, M.width - gap * (columns - 1), 10)
  local out = {}
  for r, row in ipairs(cells) do
    local wrapped, height = {}, 1
    for c = 1, columns do
      wrapped[c] = wrap(row[c], widths[c])
      height = math.max(height, #wrapped[c])
    end
    for l = 1, height do
      local parts = {}
      for c = 1, columns do
        local text = wrapped[c][l] or ""
        parts[c] = c == columns and text or (text .. (" "):rep(widths[c] - vim.fn.strdisplaywidth(text)))
      end
      table.insert(out, (table.concat(parts, (" "):rep(gap)):gsub("%s+$", "")))
    end
    if r == 1 then
      local rule = {}
      for c = 1, columns do
        rule[c] = ("-"):rep(widths[c])
      end
      table.insert(out, table.concat(rule, (" "):rep(gap)))
    end
  end
  return out
end

--- Converts one page.
---@param markdown string
---@param opts { page: string, file?: string, description?: string }
---@return docs.vimdoc.Result
function M.convert(markdown, opts)
  local ctx = { page = opts.page, file = opts.file or (opts.page .. ".md"), links = {} }
  local src = vim.split(markdown:gsub("\r\n", "\n"), "\n", { plain = true })
  local out, tags = {}, {}
  local i = 1

  local function blank()
    if #out > 0 and out[#out] ~= "" then
      table.insert(out, "")
    end
  end
  local function add_tag(tag, line)
    if vim.tbl_contains(tags, tag) then
      fail(ctx, line, "two headings make the same tag " .. tag)
    end
    table.insert(tags, tag)
  end

  -- The page title: the help file's first line, then the page's own tag.
  while i <= #src and src[i]:match("^%s*$") do
    i = i + 1
  end
  local title = src[i] and src[i]:match("^#%s+(.+)$")
  if not title then
    fail(ctx, i, "a page starts with a # title")
  end
  local file_tag = M.tag(ctx.page) .. ".txt"
  local first = "*" .. file_tag .. "*"
  local description = opts.description or title
  table.insert(
    out,
    first .. (" "):rep(math.max(2, M.width - #first - vim.fn.strdisplaywidth(description))) .. description
  )
  table.insert(out, "")
  add_tag(M.tag(ctx.page), i)
  vim.list_extend(out, heading_lines(vim.trim(inline(ctx, title, i)), M.tag(ctx.page)))
  i = i + 1

  while i <= #src do
    local line = src[i]
    local level, htext = line:match("^(#+)%s+(.+)$")
    if level then
      if #level == 1 then
        fail(ctx, i, "only the first line is a # title; use ## or ###")
      elseif #level > 3 then
        fail(ctx, i, "headings go to ### at most")
      end
      local tag = M.tag(ctx.page, htext)
      add_tag(tag, i)
      blank()
      table.insert(out, ((#level == 2) and "=" or "-"):rep(M.width))
      vim.list_extend(out, heading_lines(vim.trim(inline(ctx, htext, i)), tag))
      i = i + 1
    elseif line:match("^```") then
      local lang = line:match("^```%s*(%S*)")
      local start = i
      blank()
      table.insert(out, ">" .. lang)
      i = i + 1
      while i <= #src and not src[i]:match("^```%s*$") do
        table.insert(out, src[i] == "" and "" or ("    " .. src[i]))
        i = i + 1
      end
      if i > #src then
        fail(ctx, start, "code block not closed")
      end
      table.insert(out, "<")
      i = i + 1
    elseif line:match("^%s*|") then
      local start, rows = i, {}
      while i <= #src and src[i]:match("^%s*|") do
        table.insert(rows, src[i])
        i = i + 1
      end
      if not (rows[2] and rows[2]:match("^%s*|[%s:|%-]+|%s*$")) then
        fail(ctx, start, "a table needs a header and a | --- | separator row")
      end
      blank()
      vim.list_extend(out, table_lines(ctx, rows, start))
    elseif line:match("^%s*[-*]%s") or line:match("^%s*%d+%.%s") then
      blank()
      while i <= #src and (src[i]:match("^%s*[-*]%s") or src[i]:match("^%s*%d+%.%s")) do
        local indent, marker, body = src[i]:match("^(%s*)([-*]%s+)(.*)$")
        if not marker then
          indent, marker, body = src[i]:match("^(%s*)(%d+%.%s+)(.*)$")
        end
        local depth = #indent >= 2 and 1 or 0
        if #indent >= 6 then
          fail(ctx, i, "lists nest one level deep at most")
        end
        marker = marker:gsub("^%*", "-"):gsub("%s+$", " ")
        local item_line = i
        i = i + 1
        -- Continuation lines: indented, not a new item, not blank.
        while
          i <= #src
          and src[i]:match("^%s+%S")
          and not src[i]:match("^%s*[-*]%s")
          and not src[i]:match("^%s*%d+%.%s")
        do
          body = body .. " " .. vim.trim(src[i])
          i = i + 1
        end
        local lead = (" "):rep(depth * 4)
        vim.list_extend(out, wrap(inline(ctx, body, item_line), M.width, lead .. marker, lead .. (" "):rep(#marker)))
      end
    elseif line:match("^%s*>") then
      fail(ctx, i, "block quotes aren't supported in docs")
    elseif line:match("^%s*$") then
      i = i + 1
    else
      local start, words = i, {}
      while
        i <= #src
        and not src[i]:match("^%s*$")
        and not src[i]:match("^#")
        and not src[i]:match("^```")
        and not src[i]:match("^%s*|")
        and not src[i]:match("^%s*[-*]%s")
        and not src[i]:match("^%s*%d+%.%s")
      do
        table.insert(words, vim.trim(src[i]))
        i = i + 1
      end
      blank()
      vim.list_extend(out, wrap(inline(ctx, table.concat(words, " "), start), M.width))
    end
  end

  blank()
  table.insert(out, "vim:tw=78:ts=8:noet:ft=help:norl:")
  return { lines = out, tags = tags, links = ctx.links }
end

return M
