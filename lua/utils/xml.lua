-- XML schemas for lemminx, found the way Visual Studio finds them: by matching a document's namespace (xmlns) against
-- the targetNamespace of every schema it knows. Visual Studio keeps its schemas in a cache folder (Xml\Schemas in its
-- install); lemminx instead reads OASIS catalogs. So the schemas of Visual Studio's cache and of your own folders are
-- written into a generated catalog, one <uri name="namespace" uri="file"/> entry per namespace, rebuilt each time
-- lemminx starts (after/lsp/lemminx.lua).
-- https://learn.microsoft.com/en-us/visualstudio/xml-tools/schema-cache
-- https://github.com/redhat-developer/vscode-xml/blob/main/docs/Validation.md (XML catalog with XSD)

---@class utils.xml
local M = {}

-- How much of a schema is read to find its targetNamespace and includes: both sit in the root element and right
-- after it, so the rest of a large schema is never read.
local HEAD_BYTES = 16384

-- Namespaces whose schema is fixed here instead of taken from the folders. XSL: lemminx binds no XSLT schema to a
-- stylesheet by itself (tested: no completion in an .xsl file), and downloads the one bound here once into
-- ~/.lemminx/cache. The XSLT 2.0 schema, which covers 1.0 stylesheets too: the 3.0 one is XSD 1.1, which lemminx's
-- validator can't read (tested 2026-12-08: "There are '84' errors in schema-for-xslt30.xsd" on every stylesheet and
-- nothing validated; with 2.0, a wrong attribute is an error). 3.0-only elements (xsl:iterate, xsl:try) are errors
-- under 2.0. Visual Studio's xslt.xsd is 1.0 only. XMLSchema and the xml namespace are lemminx's own (its XSD support).
M.fixed = {
  ["http://www.w3.org/1999/XSL/Transform"] = "https://www.w3.org/2007/schema-for-xslt20.xsd",
  ["http://www.w3.org/2001/XMLSchema"] = false,
  ["http://www.w3.org/XML/1998/namespace"] = false,
}

--- Company and customer schemas: per machine, outside the dotfiles repo, since customer schemas aren't Brent's to
--- publish.
---@return string
function M.personal_dir()
  return vim.fs.joinpath(vim.fn.stdpath("data"), "xml", "schemas")
end

--- Hand-written catalog for what the generated one can't do (DTD public ids, overrides), kept in the dotfiles repo.
---@return string
function M.user_catalog()
  local config_home = vim.env.XDG_CONFIG_HOME or vim.fs.joinpath(vim.env.USERPROFILE or vim.env.HOME or "~", ".config")
  return vim.fs.joinpath(config_home, "xml", "catalog.xml")
end

--- Where the generated catalog goes.
---@return string
function M.catalog_path()
  return vim.fs.joinpath(vim.fn.stdpath("cache"), "lemminx", "catalog.xml")
end

--- Extra schema folders and the choices made between schemas of one namespace.
---@return string
function M.state_path()
  return vim.fs.joinpath(vim.fn.stdpath("state"), "xml-schemas.json")
end

---@class utils.xml.State
---@field dirs string[] schema folders added with :XmlSchemaAdd
---@field choices table<string, string> namespace to the schema picked for it

--- The saved state (folders added with :XmlSchemaAdd, and the schema picked per namespace when two claim it), always
--- with both tables: a missing or damaged file reads as empty and costs the choices, never lemminx's start.
---@param path? string the state file; the tests pass their own
---@return utils.xml.State
function M.read_state(path)
  local f = io.open(path or M.state_path(), "r")
  local state = {}
  if f then
    local ok, decoded = pcall(vim.json.decode, f:read("*a"))
    f:close()
    state = ok and type(decoded) == "table" and decoded or {}
  end
  state.dirs = type(state.dirs) == "table" and state.dirs or {}
  state.choices = type(state.choices) == "table" and state.choices or {}
  return state
end

--- Saves the state. Read before each change and written straight after (adding a folder, answering a conflict), so
--- the file always holds every choice made so far.
---@param state utils.xml.State
---@param path? string the state file; the tests pass their own
function M.write_state(state, path)
  path = path or M.state_path()
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  vim.fn.writefile({ vim.json.encode(state) }, path)
end

---@type string|false|nil
local vs_dir

--- Visual Studio's schema cache, from the newest install of any edition (found with vswhere, cached). Every Visual
--- Studio has it, with or without the C++ tools.
---@return string?
function M.vs_schema_dir()
  if vs_dir == nil then
    vs_dir = false
    -- pcall: vim.system throws when vswhere.exe isn't there (no Visual Studio).
    local ok, proc = pcall(
      vim.system,
      { require("utils.msvc").vswhere(), "-latest", "-prerelease", "-products", "*", "-property", "installationPath" },
      { text = true }
    )
    local result = ok and proc:wait() or nil
    local install = result and result.code == 0 and vim.trim(result.stdout or "") or ""
    local dir = install ~= "" and vim.fs.joinpath(install, "Xml", "Schemas")
    vs_dir = dir and vim.uv.fs_stat(dir) and vim.fs.normalize(dir) or false
  end
  return vs_dir or nil
end

--- Every schema folder: Visual Studio's cache, the personal folder, and the folders added with :XmlSchemaAdd.
---@param state utils.xml.State
---@return string[]
function M.schema_dirs(state)
  local dirs = {}
  for _, dir in ipairs(vim.list_extend({ M.vs_schema_dir() or false, M.personal_dir() }, state.dirs)) do
    if dir and vim.uv.fs_stat(dir) and not vim.list_contains(dirs, dir) then
      table.insert(dirs, dir)
    end
  end
  return dirs
end

---@class utils.xml.Schema
---@field path string
---@field ns string targetNamespace
---@field includes string[] schemas it pulls in with xs:include (same namespace), as keys (see key)

--- Paths compare without case and with one kind of slash, as Windows does.
---@param path string
---@return string
local function key(path)
  return vim.fs.normalize(path):lower()
end

--- The targetNamespace and includes of one schema; nil when it has no targetNamespace (only a file association
--- can bind those, as in Visual Studio).
---@param path string
---@return utils.xml.Schema?
function M.read_schema(path)
  local f = io.open(path, "rb")
  if not f then
    return nil
  end
  local head = f:read(HEAD_BYTES) or ""
  f:close()
  local ns = head:match('targetNamespace%s*=%s*"([^"]*)"') or head:match("targetNamespace%s*=%s*'([^']*)'")
  if not ns or ns == "" then
    return nil
  end
  local includes = {}
  for loc in head:gmatch("<[%w_]*:?include%s[^>]-schemaLocation%s*=%s*[\"']([^\"']+)[\"']") do
    if not loc:find("^%a[%w+.-]*://") then
      table.insert(includes, key(vim.fs.joinpath(vim.fs.dirname(path), loc)))
    end
  end
  return { path = vim.fs.normalize(path), ns = ns, includes = includes }
end

--- Every schema (.xsd) under the folders, each read for its targetNamespace and includes. Ten levels deep: schema
--- folders are shallow, and the limit keeps a folder added by mistake (a drive's root) from walking the whole disk.
--- Files that aren't schemas, or have no namespace, are skipped by M.read_schema.
---@param dirs string[]
---@return utils.xml.Schema[]
function M.scan(dirs)
  local schemas = {}
  for _, dir in ipairs(dirs) do
    for name, kind in vim.fs.dir(dir, { depth = 10 }) do
      if kind == "file" and name:lower():match("%.xsd$") then
        local schema = M.read_schema(vim.fs.joinpath(dir, name))
        if schema then
          table.insert(schemas, schema)
        end
      end
    end
  end
  return schemas
end

---@class utils.xml.Conflict
---@field ns string
---@field paths string[] the schemas to choose between

--- One schema per namespace. Several files of one namespace are often one schema split up (MSBuild's
--- Microsoft.Build.xsd includes Microsoft.Build.Core.xsd), so a file another of them includes is dropped first. What
--- is left with more than one file takes the saved choice, else the first by path, and is reported as a conflict.
---@param schemas utils.xml.Schema[]
---@param choices table<string, string>
---@return table<string, string> picked namespace to path, utils.xml.Conflict[] conflicts
function M.pick(schemas, choices)
  local by_ns = {}
  for _, s in ipairs(schemas) do
    if M.fixed[s.ns] == nil then
      by_ns[s.ns] = by_ns[s.ns] or {}
      table.insert(by_ns[s.ns], s)
    end
  end
  local picked, conflicts = {}, {}
  for ns, group in pairs(by_ns) do
    local included = {}
    for _, s in ipairs(group) do
      for _, inc in ipairs(s.includes) do
        included[inc] = true
      end
    end
    local paths = {}
    for _, s in ipairs(group) do
      if not included[key(s.path)] then
        table.insert(paths, s.path)
      end
    end
    -- Files that include each other in a ring leave nothing: keep them all and let the choice decide.
    if #paths == 0 then
      paths = vim.tbl_map(function(s)
        return s.path
      end, group)
    end
    table.sort(paths)
    local choice = choices[ns]
    if #paths == 1 then
      picked[ns] = paths[1]
    elseif choice and vim.list_contains(paths, choice) then
      picked[ns] = choice
    else
      picked[ns] = paths[1]
      table.insert(conflicts, { ns = ns, paths = paths })
    end
  end
  table.sort(conflicts, function(a, b)
    return a.ns < b.ns
  end)
  for ns, location in pairs(M.fixed) do
    if location then
      picked[ns] = location
    end
  end
  return picked, conflicts
end

--- Text made safe inside a catalog's attribute: a schema path or namespace with & or a quote would otherwise break the
--- catalog, and lemminx would then load none of it.
---@param s string
---@return string
local function attr(s)
  return (s:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;"))
end

--- An OASIS catalog with one uri entry per namespace, sorted so a rebuild with the same schemas writes the same file.
---@param picked table<string, string>
---@return string[]
function M.catalog_lines(picked)
  local namespaces = vim.tbl_keys(picked)
  table.sort(namespaces)
  local lines = {
    '<?xml version="1.0" encoding="UTF-8"?>',
    "<!-- Generated by lua/utils/xml.lua when lemminx starts: edits here are overwritten. -->",
    '<catalog xmlns="urn:oasis:names:tc:entity:xmlns:xml:catalog">',
  }
  for _, ns in ipairs(namespaces) do
    local location = picked[ns]
    local uri = location:find("^https?://") and location or vim.uri.from_fname(location)
    table.insert(lines, string.format('  <uri name="%s" uri="%s"/>', attr(ns), attr(uri)))
  end
  table.insert(lines, "</catalog>")
  return lines
end

---@class utils.xml.BuildOpts
---@field dirs? string[] schema folders, default schema_dirs(state)
---@field state? utils.xml.State default read_state()
---@field out? string default catalog_path()

--- Scans the schema folders and writes the catalog.
---@param opts? utils.xml.BuildOpts
---@return { catalog: string, count: integer, conflicts: utils.xml.Conflict[] }
function M.build(opts)
  opts = opts or {}
  local state = opts.state or M.read_state()
  local out = opts.out or M.catalog_path()
  local picked, conflicts = M.pick(M.scan(opts.dirs or M.schema_dirs(state)), state.choices)
  vim.fn.mkdir(vim.fs.dirname(out), "p")
  vim.fn.writefile(M.catalog_lines(picked), out)
  return { catalog = out, count = vim.tbl_count(picked), conflicts = conflicts }
end

-- MSBuild's project files: what Visual Studio's Microsoft.Build.xsd (in its schema cache, so in the catalog) describes.
M.msbuild_pattern = "**{.vcxproj,.vcxproj.filters,.vcxitems,.csproj,.vbproj,.fsproj,.proj,.props,.targets}"

--- lemminx's xml.validation.filters. MSBuild files keep their schema for completion and hover, without schema
--- validation: any element name is a property or an item type and Condition goes on any of them, which the schema
--- can't say (19 errors in its own Microsoft.Build.CommonTypes.xsd, and VCProjectVersion, IntDir, Text all reported
--- as invalid). Visual Studio reports none of these either. The first two filters are lemminx's defaults
--- (vscode-xml docs/Validation.md), repeated because its docs don't say whether a list replaces them.
---@return table[]
function M.validation_filters()
  return {
    { pattern = "**.exsd", noGrammar = "ignore", schema = { enabled = "never" } },
    { pattern = "**{.project,.classpath,plugin.xml,feature.xml,category.xml,.target,.product}", noGrammar = "ignore" },
    { pattern = M.msbuild_pattern, noGrammar = "ignore", schema = { enabled = "never" } },
  }
end

--- lemminx's xml.catalogs: the generated catalog, then the hand-written one when it exists.
---@return string[]
function M.catalogs()
  local catalogs = { M.catalog_path() }
  if vim.uv.fs_stat(M.user_catalog()) then
    table.insert(catalogs, M.user_catalog())
  end
  return catalogs
end

--- Restarts lemminx if it runs, so it reads the rebuilt catalog (it caches grammars).
function M.restart_lemminx()
  if #vim.lsp.get_clients { name = "lemminx" } > 0 then
    vim.cmd("lsp restart lemminx")
  end
end

--- Asks which schema each namespace in `conflicts` uses, one picker after another, saves the answers and rebuilds.
---@param conflicts utils.xml.Conflict[]
---@param on_done? fun()
function M.ask(conflicts, on_done)
  local state = M.read_state()
  local i = 0
  local function next_one()
    i = i + 1
    local conflict = conflicts[i]
    if not conflict then
      M.write_state(state)
      M.build { state = state }
      M.restart_lemminx()
      return on_done and on_done()
    end
    vim.ui.select(conflict.paths, {
      prompt = "Schema for " .. conflict.ns,
      format_item = function(path)
        return vim.fn.fnamemodify(path, ":~")
      end,
    }, function(path)
      -- Cancelled: nothing saved, the first one stays in use and the question comes back next time.
      if path then
        state.choices[conflict.ns] = path
      end
      next_one()
    end)
  end
  next_one()
end

-- Namespaces with more than one schema and no saved choice, from the last build; and those already asked about this
-- session, so a cancelled picker doesn't come back with every buffer.
---@type table<string, utils.xml.Conflict>
local open_conflicts = {}
local asked = {}

--- before_init for lemminx: rebuild the catalog on every start. Conflicts are asked about later, when a document
--- uses one (check_buffer): Visual Studio's cache alone has a few, for schemas you may never open.
function M.on_lemminx_start()
  open_conflicts = {}
  for _, c in ipairs(M.build().conflicts) do
    open_conflicts[c.ns] = c
  end
end

--- The namespaces a document declares (xmlns and xmlns:prefix), from its first lines.
---@param buf integer
---@return string[]
function M.namespaces(buf)
  local text = table.concat(vim.api.nvim_buf_get_lines(buf, 0, 200, false), "\n")
  local found = {}
  for ns in text:gmatch("xmlns:?[%w_.-]*%s*=%s*[\"']([^\"']+)[\"']") do
    if not vim.list_contains(found, ns) then
      table.insert(found, ns)
    end
  end
  return found
end

--- on_attach for lemminx: asks which schema to use for each namespace the document declares that has more than
--- one, once per session.
---@param buf integer
function M.check_buffer(buf)
  local todo = {}
  for _, ns in ipairs(M.namespaces(buf)) do
    if open_conflicts[ns] and not asked[ns] then
      asked[ns] = true
      table.insert(todo, open_conflicts[ns])
    end
  end
  if #todo > 0 then
    vim.schedule(function()
      M.ask(todo)
    end)
  end
end

--- :XmlSchemaAdd {file, folder or URL}. A folder is used in place, so the files a schema includes by relative path
--- keep working; a file is copied into the personal folder; a URL is downloaded there (with PowerShell, not curl,
--- which AVG blocks at work).
---@param arg string
function M.add(arg)
  local dir = M.personal_dir()
  vim.fn.mkdir(dir, "p")
  -- The restart rebuilds the catalog (on_lemminx_start) and asks about a new conflict once a document uses it.
  local function done(msg)
    local built = M.build()
    vim.notify(string.format("%s; catalog: %d namespaces", msg, built.count))
    M.restart_lemminx()
  end
  if arg:find("^https?://") then
    local name = arg:gsub("[?#].*$", ""):match("([^/]+)$") or "schema.xsd"
    local target = vim.fs.joinpath(dir, name)
    -- -Command takes the rest of the line as script text, so values go in as single-quoted strings ('' escapes ').
    local function quote(s)
      return "'" .. s:gsub("'", "''") .. "'"
    end
    vim.system(
      { "pwsh", "-NoProfile", "-Command", "Invoke-WebRequest -Uri " .. quote(arg) .. " -OutFile " .. quote(target) },
      { text = true },
      vim.schedule_wrap(function(result)
        if result.code ~= 0 then
          vim.notify("XmlSchemaAdd: download failed: " .. vim.trim(result.stderr or ""), vim.log.levels.ERROR)
          return
        end
        done("Downloaded " .. name)
      end)
    )
    return
  end
  local path = vim.fs.normalize(vim.fn.fnamemodify(vim.fn.expand(arg), ":p"))
  local stat = vim.uv.fs_stat(path)
  if not stat then
    vim.notify("XmlSchemaAdd: no such file or folder: " .. path, vim.log.levels.ERROR)
  elseif stat.type == "directory" then
    local state = M.read_state()
    if not vim.list_contains(state.dirs, path) then
      table.insert(state.dirs, path)
      M.write_state(state)
    end
    done("Added folder " .. vim.fn.fnamemodify(path, ":~"))
  else
    local schema = M.read_schema(path)
    vim.uv.fs_copyfile(path, vim.fs.joinpath(dir, vim.fs.basename(path)))
    if schema and #schema.includes > 0 then
      vim.notify(
        "XmlSchemaAdd: " .. vim.fs.basename(path) .. " includes other files; add its folder instead so they come along",
        vim.log.levels.WARN
      )
    end
    done("Copied " .. vim.fs.basename(path))
  end
end

--- :XmlSchemas: the schema folders and the namespaces with more than one schema, to choose again.
function M.show()
  local state = M.read_state()
  local dirs = M.schema_dirs(state)
  local _, conflicts = M.pick(M.scan(dirs), {})
  local lines = { "Schema folders:" }
  for _, dir in ipairs(dirs) do
    table.insert(lines, "  " .. vim.fn.fnamemodify(dir, ":~"))
  end
  vim.notify(table.concat(lines, "\n"))
  if #conflicts > 0 then
    M.ask(conflicts)
  end
end

return M
