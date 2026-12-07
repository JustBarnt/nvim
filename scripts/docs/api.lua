-- The code reference: one Markdown page per lua/utils/ module (docs/api/<module>.md), from the code's own comments and
-- LuaCATS annotations. Public functions (function M.x) and internal ones (local function x, and functions of a
-- module's local tables) both, since the comments on the internal ones carry most of the reasons things are as they
-- are. Read by scripts/docs/generate.lua, which converts the pages to :help with the hand-written ones.
-- Spec: https://claude.ai/artifact/TG7g31GxVVXJVKjhER4XPu (The code reference)
--
-- Only top-level code is read: a helper nested inside a function belongs to that function, whose comment covers it.

local M = {}

---@class docs.api.Param
---@field name string
---@field type string
---@field desc string

---@class docs.api.Entry
---@field kind "function"|"value"|"type"
---@field name string as shown: "solution.read", "read", "solution.max_scan", "utils.solution.Node"
---@field args? string a function's parameter list
---@field public boolean
---@field desc string[] description lines (a blank one between paragraphs, "  "-led ones verbatim)
---@field params docs.api.Param[] parameters, or a type's fields
---@field returns docs.api.Param[]
---@field value? string a value's assignment, when short
---@field line integer

---@class docs.api.Module
---@field name string require path: "utils.solution"
---@field short string what its public names start with: "solution"
---@field file string path from the repo root, with /
---@field intro string[]
---@field entries docs.api.Entry[]

--- The text of a comment line without its dashes: "--- text" and "-- text" -> "text"; nil for an annotation.
---@param line string
---@return string?
local function comment_text(line)
  if line:match("^%-%-%-@") then
    return nil
  end
  local text = line:match("^%-%-%-? ?(.*)$")
  return text
end

--- The LuaCATS type at the start of `text`, and the rest. A type can hold spaces inside brackets
--- (`fun(a: string): integer`, `{ a: string }`, `table<string, integer>`), and a `fun(...)` its `: return`.
---@param text string
---@return string type, string rest
function M.split_type(text)
  local depth, i = 0, 1
  local open, close = "([{<", ")]}>"
  while i <= #text do
    local ch = text:sub(i, i)
    if open:find(ch, 1, true) then
      depth = depth + 1
    elseif close:find(ch, 1, true) then
      depth = depth - 1
    elseif depth == 0 and (ch == " " or ch == ",") then
      -- fun(...): T and fun(...) : T carry on into the return type: the colon either just went by or comes next.
      local before = text:sub(1, i - 1)
      local after = text:sub(i):match("^%s*:%s*")
      if ch == " " and before:match("%):$") then
        i = i + #text:sub(i):match("^%s*") - 1
      elseif after and before:match("%)$") then
        i = i + #after - 1
      else
        break
      end
    end
    i = i + 1
  end
  return text:sub(1, i - 1), vim.trim(text:sub(i))
end

--- A `---@return` line's values: "T1 a, T2 b" is two, each a type and an optional name or description.
---@param rest string
---@return docs.api.Param[]
local function parse_returns(rest)
  local out = {}
  while rest ~= "" do
    local ty
    ty, rest = M.split_type(rest)
    if ty == "" then
      break
    end
    -- A description runs to the next ", <type> " only when the text after it starts like a type; most returns
    -- here are "T name" or "T name, T name".
    local d, more = rest:match("^([^,]*),%s*(.*)$")
    if d and more:match("^[%w_.]+[?%[%]]*%s") then
      table.insert(out, { name = "", type = ty, desc = vim.trim(d) })
      rest = more
    else
      table.insert(out, { name = "", type = ty, desc = rest })
      rest = ""
    end
  end
  return out
end

--- A comment block's description, parameters, returns and class fields.
---@param block string[]
---@return string[] desc, docs.api.Param[] params, docs.api.Param[] returns, { name: string, desc: string[], fields: docs.api.Param[] }[] classes, { name: string, type: string, desc: string[] }[] aliases
local function parse_block(block)
  local desc, params, returns, classes, aliases = {}, {}, {}, {}, {}
  local class ---@type { name: string, desc: string[], fields: docs.api.Param[] }?
  local pending_desc = {} ---@type string[] lines above an @class or @alias: its description
  for _, line in ipairs(block) do
    local tag, rest = line:match("^%-%-%-@(%w+)%s*(.*)$")
    if tag == "param" then
      local name, after = rest:match("^(%S+)%s+(.*)$")
      if name then
        local ty, d = M.split_type(after)
        table.insert(params, { name = name, type = ty, desc = d })
      end
    elseif tag == "return" then
      vim.list_extend(returns, parse_returns(rest))
    elseif tag == "class" then
      class = { name = rest:match("^(%S+)"), desc = pending_desc, fields = {} }
      table.insert(classes, class)
      pending_desc, desc = {}, {}
    elseif tag == "field" and class then
      local name, after = rest:match("^(%S+)%s+(.*)$")
      if name then
        local ty, d = M.split_type(after)
        table.insert(class.fields, { name = name, type = ty, desc = d })
      end
    elseif tag == "alias" then
      local name, ty = rest:match("^(%S+)%s+(.+)$")
      if name then
        table.insert(aliases, { name = name, type = ty, desc = pending_desc })
        pending_desc, desc = {}, {}
      end
    elseif not tag then
      local text = comment_text(line)
      if text then
        if class then
          -- Lines after a class's fields describe what follows, not the class.
          class = nil
        end
        table.insert(desc, text)
        table.insert(pending_desc, text)
      end
    end
  end
  return desc, params, returns, classes, aliases
end

--- The module's opening comment, up to its first line of code.
---@param lines string[]
---@return string[]
local function intro_of(lines)
  local out = {}
  for _, line in ipairs(lines) do
    if not line:match("^%-%-") then
      break
    end
    local text = comment_text(line)
    if text then
      table.insert(out, text)
    end
  end
  return out
end

--- Reads one module.
---@param root string
---@param rel string "lua/utils/solution.lua"
---@return docs.api.Module
function M.read(root, rel)
  local lines = vim.fn.readfile(root .. "/" .. rel)
  local name = rel:gsub("^lua/", ""):gsub("%.lua$", ""):gsub("/init$", ""):gsub("/", ".")
  local short = name:match("([^.]+)$")
  local module = { name = name, short = short, file = rel, intro = intro_of(lines), entries = {} }
  -- The module's table is whatever it returns: M almost everywhere, R in the dataflow language rules, whose R.variable
  -- and R.body are the interface the analysis calls.
  local mod = "M"
  for i = #lines, 1, -1 do
    local returned = lines[i]:match("^return ([%a_][%w_]*)%s*$")
    if returned then
      mod = returned
      break
    end
  end
  local mod_dot = "^" .. vim.pesc(mod) .. "%."

  -- The opening comment is the module's, not the first declaration's.
  local first_code = #lines + 1
  for i, line in ipairs(lines) do
    if not line:match("^%-%-") then
      first_code = i
      break
    end
  end

  local block = {}
  for i = first_code, #lines do
    local line = lines[i]
    if line:match("^%-%-") then
      table.insert(block, line)
    else
      local desc, params, returns, classes, aliases = parse_block(block)
      for _, c in ipairs(classes) do
        table.insert(module.entries, {
          kind = "type",
          name = c.name,
          public = true,
          desc = c.desc,
          params = c.fields,
          returns = {},
          line = i,
        })
      end
      for _, a in ipairs(aliases) do
        table.insert(module.entries, {
          kind = "type",
          name = a.name,
          public = true,
          desc = vim.list_extend({ "One of: `" .. a.type .. "`." }, a.desc),
          params = {},
          returns = {},
          line = i,
        })
      end
      local fname, args = line:match("^function ([%w_.:]+)%((.-)%)")
      local lname, largs = line:match("^local function ([%w_]+)%((.-)%)")
      local vname, value = line:match("^" .. vim.pesc(mod) .. "%.([%w_]+)%s*=%s*(.-)%s*$")
      if fname then
        local public = fname:match(mod_dot) ~= nil
        table.insert(module.entries, {
          kind = "function",
          name = public and (short .. fname:sub(#mod + 1)) or fname,
          args = args,
          public = public,
          desc = desc,
          params = params,
          returns = returns,
          line = i,
        })
      elseif lname then
        table.insert(module.entries, {
          kind = "function",
          name = lname,
          args = largs,
          public = false,
          desc = desc,
          params = params,
          returns = returns,
          line = i,
        })
      elseif vname and not value:match("^function") then
        table.insert(module.entries, {
          kind = "value",
          name = short .. "." .. vname,
          public = true,
          desc = desc,
          params = {},
          returns = {},
          -- A one-line value shows; a table or anything long points at the source.
          value = (#value <= 60 and not value:match("[{(]%s*$")) and value or nil,
          line = i,
        })
      end
      block = {}
    end
  end
  return module
end

--- Every module under lua/utils/, as paths from the root, in a stable order.
---@param root string
---@return string[]
function M.files(root)
  local out = {}
  for name, kind in vim.fs.dir(root .. "/lua/utils", { depth = math.huge }) do
    if kind == "file" and name:match("%.lua$") then
      table.insert(out, "lua/utils/" .. name)
    end
  end
  table.sort(out)
  return out
end

-- Markdown --------------------------------------------------------------------------------------------------------

--- Comment text made safe for Markdown: outside code spans, < * _ that Markdown would read as HTML or emphasis are
--- escaped; inside a table, | too.
---@param text string
---@param in_table? boolean
---@return string
local function md(text, in_table)
  local out = {}
  local pos = 1
  while pos <= #text do
    local s, e = text:find("`[^`]*`", pos)
    local plain = text:sub(pos, (s or #text + 1) - 1)
    plain = plain:gsub("<(%a)", "\\<%1"):gsub("%*", "\\*"):gsub("(%W)_", "%1\\_"):gsub("^_", "\\_")
    if in_table then
      plain = plain:gsub("|", "\\|")
    end
    table.insert(out, plain)
    if not s then
      break
    end
    local code = text:sub(s, e)
    table.insert(out, in_table and (code:gsub("|", "\\|")) or code)
    pos = e + 1
  end
  return table.concat(out)
end

-- md for the other generated pages: the keymaps cheat sheet escapes its descriptions the same way.
M.escape = md

--- Description lines as Markdown: paragraphs joined, lines led by two spaces kept verbatim in a code block.
---@param desc string[]
---@return string[]
local function description(desc)
  local out, para, verbatim = {}, {}, {}
  local function flush()
    if #para > 0 then
      table.insert(out, md(table.concat(para, " ")))
      table.insert(out, "")
      para = {}
    end
    if #verbatim > 0 then
      table.insert(out, "```text")
      vim.list_extend(out, verbatim)
      table.insert(out, "```")
      table.insert(out, "")
      verbatim = {}
    end
  end
  for _, line in ipairs(desc) do
    if line:match("^%s*$") then
      flush()
    elseif line:match("^  ") then
      if #para > 0 then
        flush()
      end
      table.insert(verbatim, line)
    else
      if #verbatim > 0 then
        flush()
      end
      table.insert(para, vim.trim(line))
    end
  end
  flush()
  return out
end

--- An entry's heading: its bare name, so its :help tag is short (config-api-solution_view-set_open) and GitHub's
--- anchor too (#set_open); the full signature follows on its own line. A type keeps its full name: that is how code
--- refers to it.
---@param entry docs.api.Entry
---@param short string the module's short name
---@return string
local function heading(entry, short)
  if entry.kind == "type" then
    return "### `" .. entry.name .. "`"
  end
  return "### `" .. (entry.name:gsub("^" .. vim.pesc(short) .. "%.", "")) .. "`"
end

---@param rows docs.api.Param[]
---@param first string the first column's header
---@return string[]
local function param_table(rows, first)
  local out = { ("| %s | Type | Description |"):format(first), "| --- | --- | --- |" }
  for _, p in ipairs(rows) do
    -- (Parentheses: gsub's count would otherwise become format's next argument.)
    table.insert(out, ("| `%s` | `%s` | %s |"):format(p.name, (p.type:gsub("|", "\\|")), md(p.desc, true)))
  end
  return out
end

--- One module's page.
---@param module docs.api.Module
---@return string[] lines, string[] undocumented "file:line name" of each function with no description
function M.page(module)
  local out = { "# `" .. module.name .. "`", "" }
  vim.list_extend(out, description(module.intro))
  vim.list_extend(
    out,
    { "Source: `" .. module.file .. "`. Generated from its comments by `scripts/docs/api.lua`.", "" }
  )
  local undocumented = {}
  local used = {} ---@type table<string, boolean>

  local sections = {
    {
      title = "Public functions",
      pick = function(e)
        return e.kind == "function" and e.public
      end,
    },
    {
      title = "Internal functions",
      pick = function(e)
        return e.kind == "function" and not e.public
      end,
    },
    {
      title = "Settings and values",
      pick = function(e)
        return e.kind == "value"
      end,
    },
    {
      title = "Types",
      pick = function(e)
        return e.kind == "type"
      end,
    },
  }
  for _, section in ipairs(sections) do
    local entries = vim.tbl_filter(section.pick, module.entries)
    if #entries > 0 then
      vim.list_extend(out, { "## " .. section.title, "" })
      for _, entry in ipairs(entries) do
        local h = heading(entry, module.short)
        -- Two entries can show alike (M.read and a local read): the second gets its line.
        if used[h] then
          h = h .. " (line " .. entry.line .. ")"
        end
        used[h] = true
        vim.list_extend(out, { h, "" })
        if entry.kind == "function" then
          vim.list_extend(out, { "`" .. entry.name .. "(" .. entry.args .. ")`", "" })
        end
        if #entry.desc == 0 and entry.kind == "function" then
          table.insert(undocumented, ("%s:%d %s"):format(module.file, entry.line, entry.name))
        end
        vim.list_extend(out, description(entry.desc))
        if entry.value then
          vim.list_extend(out, { "Default: `" .. entry.value .. "`", "" })
        end
        if #entry.params > 0 then
          vim.list_extend(out, param_table(entry.params, entry.kind == "type" and "Field" or "Parameter"))
          table.insert(out, "")
        end
        if #entry.returns > 0 then
          for _, r in ipairs(entry.returns) do
            table.insert(out, "- Returns `" .. r.type .. "`" .. (r.desc ~= "" and (": " .. md(r.desc)) or ""))
          end
          table.insert(out, "")
        end
        table.insert(out, ("Defined at line %d."):format(entry.line))
        table.insert(out, "")
      end
    end
  end
  while out[#out] == "" do
    table.remove(out)
  end
  return out, undocumented
end

--- The first sentence of a module's introduction, for the index.
---@param intro string[]
---@return string
local function summary(intro)
  local para = {}
  for _, line in ipairs(intro) do
    if line:match("^%s*$") then
      break
    end
    table.insert(para, vim.trim(line))
  end
  local text = table.concat(para, " ")
  -- To the first full stop: a colon usually opens a list ("Debugger setup: ..."), which the summary needs.
  return text:match("^(.-[.!?])%s") or text
end

--- Every module's page, by its path under the root (docs/api/<module>.md), the index of them (docs/api.md, tag
--- config-api), and the functions with no description.
---@param root string
---@return table<string, string[]> pages, string[] undocumented
function M.build(root)
  local pages, undocumented = {}, {}
  local index = {
    "# Code reference",
    "",
    "One page per module in `lua/utils/`, generated from the code's comments: what each function does, and, for the "
      .. "internal ones especially, why it is done that way. In Neovim, `:help config-api-<module>` opens a module's "
      .. "page.",
    "",
    "| Module | What it is |",
    "| --- | --- |",
  }
  for _, rel in ipairs(M.files(root)) do
    local module = M.read(root, rel)
    local lines, missing = M.page(module)
    local file = module.name:gsub("^utils%.", "") .. ".md"
    pages["docs/api/" .. file] = lines
    vim.list_extend(undocumented, missing)
    table.insert(index, ("| [`%s`](api/%s) | %s |"):format(module.name, file, md(summary(module.intro), true)))
  end
  pages["docs/api.md"] = index
  return pages, undocumented
end

return M
