-- Treesitter helpers: whether a parser or query exists, an indentexpr that falls back when one doesn't, XML's own
-- indent, and grammar sources fetched with git so parsers compile without curl.

---@class utils.treesitter
local M = {}

---@type table<string, boolean>
local queries = {}

--- Forgets cached query lookups, so a parser installed since then is seen.
function M.reset()
  queries = {}
end

--- Whether `lang` has the named query, cached: indentexpr asks on every line, and query.get parses the query files.
---@param lang string
---@param query string
---@return boolean
local function have_query(lang, query)
  local key = lang .. ":" .. query
  if queries[key] == nil then
    queries[key] = vim.treesitter.query.get(lang, query) ~= nil
  end
  return queries[key]
end

--- Whether a parser (and optionally a query) exists for a buffer or filetype. Counts parsers bundled with Neovim
--- as well as ones nvim-treesitter installed, because language.add finds any parser on the runtimepath.
---@param what? string|integer filetype, or buffer number (default: current buffer)
---@param query? string query name such as "highlights", "folds" or "textobjects"
---@return boolean
function M.have(what, query)
  what = what or vim.api.nvim_get_current_buf()
  local ft = type(what) == "number" and vim.bo[what].filetype or what --[[@as string]]
  local lang = vim.treesitter.language.get_lang(ft)
  if lang == nil then
    return false
  end
  local ok, added = pcall(vim.treesitter.language.add, lang)
  if not (ok and added) then
    return false
  end
  return query == nil or have_query(lang, query)
end

-- Grammar sources fetched with git, so nvim-treesitter compiles from a local folder instead of downloading with
-- curl. curl is blocked by antivirus at work; git over HTTPS is not.

--- Folder for a grammar repo's source. Keyed by repo, because some repos hold several parsers (typescript and tsx).
---@param url string
---@return string
function M.grammar_dir(url)
  local name = url:gsub("%.git$", ""):match("[^/]+$")
  return vim.fs.joinpath(vim.fn.stdpath("cache"), "ts-grammars", name)
end

--- Commit checked out in a fetched grammar folder. Reads the file, not `git rev-parse`, because the TSUpdate hook
--- checks every parser nvim-treesitter knows (hundreds) each time it runs.
---@param dir string
---@return string?
local function fetched_revision(dir)
  local ok, lines = pcall(vim.fn.readfile, vim.fs.joinpath(dir, ".git", "HEAD"), "", 1)
  return ok and lines[1] or nil
end

--- Points each parser's install_info at its fetched source, when that source is at the revision nvim-treesitter
--- pins. Others keep the normal download. Run from `User TSUpdate`: nvim-treesitter reloads its parser table and
--- fires that event before every install.
function M.use_fetched_grammars()
  for _, parser in pairs(require("nvim-treesitter.parsers")) do
    local info = type(parser) == "table" and parser.install_info or nil
    if info and info.url and info.revision and not info.path then
      local dir = M.grammar_dir(info.url)
      if fetched_revision(dir) == info.revision then
        info.path = dir
      end
    end
  end
end

--- Creates the `User TSUpdate` hook that makes every install compile from the fetched sources. Called from the
--- plugin's init and again from its build: when lazy.nvim installs a missing plugin at startup, it runs build before
--- any plugin's init. The augroup is cleared each time, so calling it twice leaves one hook.
function M.register_fetch_hook()
  vim.api.nvim_create_autocmd("User", {
    group = vim.api.nvim_create_augroup("barnt/treesitter_git", { clear = true }),
    pattern = "TSUpdate",
    desc = "Compile parsers from grammar sources fetched with git",
    callback = function()
      M.use_fetched_grammars()
    end,
  })
end

-- Grammar repos fetched at once. A fresh install fetches about 50, and every git process at work goes through the
-- antivirus scan.
local parallel_fetches = 4

--- Fetches each language's grammar at the revision nvim-treesitter pins: one commit, no history, a few repos at a
--- time. Returns a task whose result is the languages that failed; it completes on the main loop, so on_complete
--- callbacks can call any API.
---@param langs string[]
---@return vim.async.Task
function M.fetch(langs)
  local parsers = require("nvim-treesitter.parsers")
  return vim.async.run(function()
    local limit = vim.async.semaphore(parallel_fetches)
    local failed, started, tasks = {}, {}, {}
    for _, lang in ipairs(langs) do
      local info = parsers[lang] and parsers[lang].install_info
      local dir = info and info.url and M.grammar_dir(info.url)
      if dir and info.revision and not started[dir] and fetched_revision(dir) ~= info.revision then
        started[dir] = true
        table.insert(
          tasks,
          vim.async.run(function()
            limit:with(function()
              vim.fs.mkdir(dir, { parents = true })
              for _, step in ipairs {
                { "git", "-C", dir, "init", "--quiet" },
                { "git", "-C", dir, "fetch", "--quiet", "--depth", "1", info.url, info.revision },
                { "git", "-C", dir, "checkout", "--quiet", "--force", "FETCH_HEAD" },
              } do
                -- pawait: vim.system throws when it can't start git.
                local ok, result = vim.async.pawait(3, vim.system, step, { text = true })
                if not (ok and result.code == 0) then
                  table.insert(failed, lang)
                  return
                end
              end
            end)
          end)
        )
      end
    end
    for _, task in ipairs(tasks) do
      vim.async.await(task)
    end
    vim.async.await(1, vim.schedule)
    return failed
  end)
end

--- 'indentexpr' for buffers with a parser: nvim-treesitter's indent when the language has an indents query, else
--- -1, which keeps the current line's indent.
function M.indentexpr()
  return M.have(nil, "indents") and require("nvim-treesitter").indentexpr() or -1
end

-- Filetypes Neovim indents with runtime/indent/xml.vim.
local XML_FILETYPES = { xml = true, xsd = true, xslt = true, svg = true }

--- Whether `ft` is an XML filetype. These indent and fold without Treesitter: both of its ways work on the whole
--- document after every edit, which a multi-megabyte XML file makes take seconds.
---@param ft string
---@return boolean
function M.is_xml(ft)
  return XML_FILETYPES[ft] == true
end

--- For XML filetypes, indents with Neovim's own XmlIndentGet instead of Treesitter; true when it did. nvim-treesitter's
--- indentexpr collects the indent captures of the whole file on every call (get_indents in nvim-treesitter's
--- indent.lua, cached per tree root, and every edit makes a new root): 5.8 s per new line in a 2.4 MB XML file, against
--- 27 ms here. The second argument is 0, not the script's own 1: with 1 it finds tags through regex syntax groups,
--- which Treesitter highlighting replaces, and indents nothing.
---@param buf integer
---@param ft string
---@return boolean
function M.xml_indent(buf, ft)
  if not M.is_xml(ft) or vim.fn.exists("*XmlIndentGet") == 0 then
    return false
  end
  vim.bo[buf].indentexpr = "XmlIndentGet(v:lnum,0)"
  return true
end

return M
