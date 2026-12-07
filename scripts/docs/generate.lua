-- Builds every generated documentation file from docs/ and keeps them current: doc/config-*.txt from each Markdown
-- page (scripts/docs/vimdoc.lua), and doc/tags. `check` compares with what is committed, `write` replaces it.
-- Run through scripts/docs.lua; check.ps1's `docs` check calls it.
-- Spec: https://claude.ai/artifact/TG7g31GxVVXJVKjhER4XPu (The generator, Kept current)

local M = {}

-- The converter beside this file, whatever root is being built (the tests build docs in temporary folders).
-- (The parentheses keep gsub's second result, the count, from reaching normalize as its opts.)
local here = vim.fs.dirname(vim.fs.normalize((debug.getinfo(1, "S").source:gsub("^@", ""))))
local vimdoc = dofile(here .. "/vimdoc.lua")
local api = dofile(here .. "/api.lua")
local keymaps = dofile(here .. "/keymaps.lua")

-- Markdown pages the generator writes itself (the code reference and its index, the keymaps); everything else under
-- docs/ is written by hand.
local function generated_md(rel)
  return rel:match("^docs/api/") ~= nil or rel == "docs/api.md" or rel == "docs/keymaps.md"
end

--- The hand-written Markdown pages under docs/, as paths relative to the repo root with /, in a stable order.
---@param root string
---@return string[]
function M.pages(root)
  local docs = root .. "/docs"
  if not vim.uv.fs_stat(docs) then
    return {}
  end
  local out = {}
  for name, kind in vim.fs.dir(docs, { depth = math.huge }) do
    local rel = "docs/" .. name
    if kind == "file" and name:match("%.md$") and not generated_md(rel) then
      table.insert(out, rel)
    end
  end
  table.sort(out)
  return out
end

---@param path string
---@return string[]
local function read_lines(path)
  -- Without the \r of a file checked out with CRLF: a comparison is about the text, not git's line endings.
  return vim.tbl_map(function(l)
    return (l:gsub("\r$", ""))
  end, vim.fn.readfile(path))
end

---@class docs.Build
---@field files table<string, string[]> generated files by path relative to the root, with /
---@field errors string[] what stops the docs being right: unsupported Markdown, a link to no heading, two pages with one name
---@field notes string[] the functions in lua/utils/ with no description; check counts each as a problem

--- Every generated file, built in memory.
---@param root string
--- `api = false` leaves out the code reference and `keymaps = false` the cheat sheet, for the tests' small trees. A
--- tree without an init.lua gets no cheat sheet either way.
---@param opts? { api?: boolean, keymaps?: boolean }
---@return docs.Build
function M.build(root, opts)
  local files, errors, tags = {}, {}, {}
  local notes = {}
  local links = {} ---@type { tag: string, where: string }[]
  local seen = {} ---@type table<string, string> page name -> its file

  -- Markdown to convert: the hand-written pages from disk, and the code reference built here (also written as
  -- Markdown, for GitHub).
  local sources = {} ---@type { rel: string, lines: string[] }[]
  for _, rel in ipairs(M.pages(root)) do
    table.insert(sources, { rel = rel, lines = read_lines(root .. "/" .. rel) })
  end
  if not (opts and opts.api == false) and vim.uv.fs_stat(root .. "/lua/utils") then
    local pages, undocumented = api.build(root)
    local names = vim.tbl_keys(pages)
    table.sort(names)
    for _, rel in ipairs(names) do
      files[rel] = pages[rel]
      table.insert(sources, { rel = rel, lines = pages[rel] })
    end
    for _, u in ipairs(undocumented) do
      table.insert(notes, u .. ": no description")
    end
  end
  -- The cheat sheet starts the config twice, so it is only built for a tree that is a config.
  if not (opts and opts.keymaps == false) and vim.uv.fs_stat(root .. "/init.lua") then
    local lines, problems = keymaps.build(root)
    vim.list_extend(errors, problems)
    if #problems == 0 then
      files["docs/keymaps.md"] = lines
      table.insert(sources, { rel = "docs/keymaps.md", lines = lines })
    end
  end

  for _, source in ipairs(sources) do
    local rel = source.rel
    local page = vimdoc.page_of(rel)
    if seen[page] then
      table.insert(errors, ("%s and %s both make the page %s"):format(seen[page], rel, vimdoc.tag(page)))
    else
      seen[page] = rel
      local ok, result = pcall(vimdoc.convert, table.concat(source.lines, "\n"), {
        page = page,
        file = rel,
      })
      if not ok then
        table.insert(errors, tostring(result))
      else
        local help = "doc/" .. vimdoc.tag(page) .. ".txt"
        files[help] = result.lines
        for _, tag in ipairs(result.tags) do
          tags[tag] = vim.fs.basename(help)
        end
        for _, link in ipairs(result.links) do
          table.insert(links, { tag = link.tag, where = ("%s:%d"):format(rel, link.line) })
        end
      end
    end
  end

  for _, link in ipairs(links) do
    if not tags[link.tag] then
      table.insert(errors, ("%s: links to %s, which no page defines"):format(link.where, link.tag))
    end
  end

  -- doc/tags as :helptags writes it (tag, file, search pattern), built here so the bytes are the same everywhere.
  if next(tags) then
    local names = vim.tbl_keys(tags)
    table.sort(names)
    files["doc/tags"] = vim.tbl_map(function(tag)
      return ("%s\t%s\t/*%s*"):format(tag, tags[tag], tag)
    end, names)
  end
  return { files = files, errors = errors, notes = notes }
end

--- Generated files on disk that the build no longer makes (a page removed or renamed).
---@param root string
---@param files table<string, string[]>
---@return string[]
local function extras(root, files)
  local out = {}
  local doc = root .. "/doc"
  if vim.uv.fs_stat(doc) then
    for name, kind in vim.fs.dir(doc) do
      local rel = "doc/" .. name
      if kind == "file" and (name == "tags" or name:match("^config%-.*%.txt$")) and not files[rel] then
        table.insert(out, rel)
      end
    end
  end
  -- A code reference page for a module that is gone.
  local api_dir = root .. "/docs/api"
  if vim.uv.fs_stat(api_dir) then
    for name, kind in vim.fs.dir(api_dir) do
      local rel = "docs/api/" .. name
      if kind == "file" and name:match("%.md$") and not files[rel] then
        table.insert(out, rel)
      end
    end
  end
  table.sort(out)
  return out
end

--- What is wrong with the committed docs: the build's errors, each function with no description, then each
--- generated file that is stale, missing or no longer generated. Empty when all is current.
---@param root string
---@return string[] problems
function M.check(root)
  local build = M.build(root)
  local problems = vim.list_extend(vim.list_slice(build.errors), build.notes)
  local paths = vim.tbl_keys(build.files)
  table.sort(paths)
  for _, rel in ipairs(paths) do
    local path = root .. "/" .. rel
    if not vim.uv.fs_stat(path) then
      table.insert(problems, rel .. ": missing")
    elseif not vim.deep_equal(read_lines(path), build.files[rel]) then
      table.insert(problems, rel .. ": stale")
    end
  end
  for _, rel in ipairs(extras(root, build.files)) do
    table.insert(problems, rel .. ": no page makes it any more")
  end
  return problems
end

--- Writes every generated file and removes the ones no page makes any more. Writes nothing when the build has
--- errors, so a broken page never half-replaces the docs.
---@param root string
---@return string[] errors, string[] written, string[] removed
function M.write(root)
  local build = M.build(root)
  if #build.errors > 0 then
    return build.errors, {}, {}
  end
  local written = {}
  for rel, lines in pairs(build.files) do
    local path = root .. "/" .. rel
    vim.fn.mkdir(vim.fs.dirname(path), "p")
    vim.fn.writefile(lines, path)
    table.insert(written, rel)
  end
  local removed = extras(root, build.files)
  for _, rel in ipairs(removed) do
    os.remove(root .. "/" .. rel)
  end
  table.sort(written)
  return {}, written, removed
end

return M
