-- Treesitter helpers: whether a parser or query exists, foldexpr and indentexpr that fall back when one doesn't, and
-- grammar sources fetched with git so parsers compile without curl.

---@class utils.treesitter
local M = {}

---@type table<string, boolean>
local queries = {}

--- Forgets cached query lookups, so a parser installed since then is seen.
function M.reset()
  queries = {}
end

--- Whether `lang` has the named query, cached: foldexpr and indentexpr ask on every line, and query.get parses
--- the query files.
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

--- Fetches each language's grammar at the revision nvim-treesitter pins: one commit, no history. Runs in parallel
--- and calls on_done (scheduled) with the languages that failed.
---@param langs string[]
---@param on_done fun(failed: string[])
function M.fetch(langs, on_done)
  local parsers = require("nvim-treesitter.parsers")
  local failed, pending, started = {}, 0, {}

  local function finish()
    pending = pending - 1
    if pending == 0 then
      vim.schedule(function()
        on_done(failed)
      end)
    end
  end

  for _, lang in ipairs(langs) do
    local info = parsers[lang] and parsers[lang].install_info
    local dir = info and info.url and M.grammar_dir(info.url)
    if dir and info.revision and not started[dir] and fetched_revision(dir) ~= info.revision then
      started[dir] = true
      pending = pending + 1
      vim.fn.mkdir(dir, "p")
      local steps = {
        { "git", "-C", dir, "init", "--quiet" },
        { "git", "-C", dir, "fetch", "--quiet", "--depth", "1", info.url, info.revision },
        { "git", "-C", dir, "checkout", "--quiet", "--force", "FETCH_HEAD" },
      }
      local function run(i)
        if i > #steps then
          return finish()
        end
        vim.system(steps[i], { text = true }, function(r)
          if r.code ~= 0 then
            table.insert(failed, lang)
            return finish()
          end
          run(i + 1)
        end)
      end
      run(1)
    end
  end

  if pending == 0 then
    vim.schedule(function()
      on_done(failed)
    end)
  end
end

--- 'foldexpr' for buffers with a parser: Treesitter folds when the language has a folds query, else no folds ("0")
--- rather than an error.
function M.foldexpr()
  return M.have(nil, "folds") and vim.treesitter.foldexpr() or "0"
end

--- 'indentexpr' for buffers with a parser: nvim-treesitter's indent when the language has an indents query, else
--- -1, which keeps the current line's indent.
function M.indentexpr()
  return M.have(nil, "indents") and require("nvim-treesitter").indentexpr() or -1
end

-- Filetypes Neovim indents with runtime/indent/xml.vim.
local XML_FILETYPES = { xml = true, xsd = true, xslt = true, svg = true }

--- For XML filetypes, indents with Neovim's own XmlIndentGet instead of Treesitter; true when it did. nvim-treesitter's
--- indentexpr collects the indent captures of the whole file on every call (get_indents in nvim-treesitter's
--- indent.lua, cached per tree root, and every edit makes a new root): 5.8 s per new line in a 2.4 MB XML file, against
--- 27 ms here. The second argument is 0, not the script's own 1: with 1 it finds tags through regex syntax groups,
--- which Treesitter highlighting replaces, and indents nothing.
---@param buf integer
---@param ft string
---@return boolean
function M.xml_indent(buf, ft)
  if not XML_FILETYPES[ft] or vim.fn.exists("*XmlIndentGet") == 0 then
    return false
  end
  vim.bo[buf].indentexpr = "XmlIndentGet(v:lnum,0)"
  return true
end

return M
