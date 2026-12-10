local is_vsneo = vim.g.vsneo ~= nil
-- VSNeo never installs (it shares the terminal's nvim-data). Tests set NVIM_CONFIG_TEST so a run compiles nothing.
local skip_install = is_vsneo or vim.env.NVIM_CONFIG_TEST == "1"

-- stylua: ignore start
local ensure_installed = {
  "bash", "blade", "c", "c_sharp", "cmake", "cpp", "css",
  "diff", "git_config", "gitcommit", "git_rebase", "gitignore",
  "gitattributes", "go", "gomod", "gosum", "gowork",
  "html", "html_tags", "ini", "javascript", "jsdoc", "json",
  "json5", "just", "luadoc",
  "luap", "nu",
  "powershell", "prisma", "php", "printf", "qmljs", "query",
  "regex", "rust", "scheme", "scss", "sql", "svelte", "toml",
  "tsx", "typescript", "vim", "vimdoc", "xml", "yaml",
}
-- stylua: ignore end

return {
  {
    "nvim-treesitter/nvim-treesitter",
    branch = "main",
    vsneo = true,
    -- The main branch does not support lazy-loading.
    lazy = false,
    -- Fetch grammar sources with git first, so the update compiles them instead of downloading with curl.
    -- An update moves the pinned revisions, so the fetch must follow every update.
    build = function()
      -- When lazy.nvim installs nvim-treesitter at startup (it was missing), build runs before any init and before
      -- the plugin's plugin/ files are sourced: neither the hook nor :TSUpdate exists yet. So the hook is registered
      -- here too, and the update goes through the Lua API that :TSUpdate itself calls.
      Utils.treesitter.register_fetch_hook()
      Utils.treesitter.fetch(ensure_installed):on_complete(function()
        require("nvim-treesitter").update(nil, { summary = true })
      end)
    end,
    init = function()
      -- In init, not config: on an install or update, build runs before config, and the hook must already exist.
      Utils.treesitter.register_fetch_hook()
    end,
    opts_extend = { "ensure_installed" },
    opts = { ensure_installed = ensure_installed },
    config = function(_, opts)
      local TS = require("nvim-treesitter")
      TS.setup()

      vim.treesitter.language.register("javascript", "babel")

      -- VSNeo stops highlighting itself and draws with Visual Studio. Parsers are only read there, by textobjects
      -- and ts-comments.
      if is_vsneo then
        return
      end

      if not skip_install then
        local installed = TS.get_installed("parsers")
        local missing = vim.tbl_filter(function(lang)
          return not vim.list_contains(installed, lang)
        end, opts.ensure_installed or {})
        if #missing > 0 then
          Utils.treesitter.fetch(missing):on_complete(function()
            TS.install(missing, { summary = true }):await(Utils.treesitter.reset)
          end)
        end
      end

      vim.api.nvim_create_autocmd("FileType", {
        group = vim.api.nvim_create_augroup("barnt/treesitter", { clear = true }),
        desc = "Start Treesitter highlighting, indent and folds",
        callback = function(ev)
          if not Utils.treesitter.have(ev.match) then
            return
          end
          if Utils.treesitter.have(ev.match, "highlights") then
            pcall(vim.treesitter.start, ev.buf)
          end
          -- XML gets Neovim's own indent instead: Treesitter's is too slow there (Utils.treesitter.xml_indent).
          if not Utils.treesitter.xml_indent(ev.buf, ev.match) and Utils.treesitter.have(ev.match, "indents") then
            vim.bo[ev.buf].indentexpr = Utils.treesitter.indentexpr
          end
          -- Folds for this buffer in this window (vim.wo[0][0], like :setlocal), so another buffer shown here later
          -- keeps its own. XML folds by indent: Treesitter folds reparse the whole tree after every edit, about 0.4 s
          -- in a 5 MB file, and XML's indentation is its structure. vim.treesitter.foldexpr itself, not a wrapper:
          -- it runs on every line, and returns 0 for a buffer without a parser or folds query.
          if Utils.treesitter.is_xml(ev.match) then
            vim.wo[0][0].foldmethod = "indent"
          elseif Utils.treesitter.have(ev.match, "folds") then
            vim.wo[0][0].foldmethod = "expr"
            vim.wo[0][0].foldexpr = vim.treesitter.foldexpr
          end
        end,
      })
    end,
  },
  {
    "nvim-treesitter/nvim-treesitter-textobjects",
    branch = "main",
    vsneo = true,
    -- Loaded with its parent, which is not lazy, so FileType for the first buffer is not missed.
    lazy = false,
    dependencies = { "nvim-treesitter/nvim-treesitter" },
    opts = {
      move = {
        enable = true,
        set_jumps = true,
        -- Extension to create buffer-local keymaps - source: https://github.com/LazyVim/LazyVim/blob/c64a61734fc9d45470a72603395c02137802bc6f/lua/lazyvim/plugins/treesitter.lua#L148
        -- No class-end moves: ]C and [C are Neovim's jumps between multicursors (`:h ]C`).
        keys = {
          goto_next_start = { ["]f"] = "@function.outer", ["]c"] = "@class.outer", ["]a"] = "@parameter.inner" },
          goto_next_end = { ["]F"] = "@function.outer", ["]A"] = "@parameter.inner" },
          goto_previous_start = { ["[f"] = "@function.outer", ["[c"] = "@class.outer", ["[a"] = "@parameter.inner" },
          goto_previous_end = { ["[F"] = "@function.outer", ["[A"] = "@parameter.inner" },
        },
      },
    },
    config = function(_, opts)
      require("nvim-treesitter-textobjects").setup(opts)

      ---@param buf integer
      local function attach(buf)
        local ft = vim.bo[buf].filetype
        if not (vim.tbl_get(opts, "move", "enable") and Utils.treesitter.have(ft, "textobjects")) then
          return
        end

        ---@type table<string, table<string, string>>
        local moves = vim.tbl_get(opts, "move", "keys") or {}

        for method, keymaps in pairs(moves) do
          for key, query in pairs(keymaps) do
            local queries = type(query) == "table" and query or { query }
            local parts = {}
            for _, q in ipairs(queries) do
              local part = q:gsub("@", ""):gsub("%..*", "")
              part = part:sub(1, 1):upper() .. part:sub(2)
              table.insert(parts, part)
            end
            local desc = table.concat(parts, " or ")
            desc = (key:sub(1, 1) == "[" and "Prev " or "Next ") .. desc
            desc = desc .. (key:sub(2, 2) == key:sub(2, 2):upper() and " End" or " Start")
            vim.keymap.set({ "n", "x", "o" }, key, function()
              require("nvim-treesitter-textobjects.move")[method](query, "textobjects")
            end, { buffer = buf, desc = desc, silent = true })
          end
        end
      end

      vim.api.nvim_create_autocmd("FileType", {
        group = vim.api.nvim_create_augroup("barnt/textobjects", { clear = true }),
        desc = "Treesitter textobject moves for buffers with a parser",
        callback = function(ev)
          attach(ev.buf)
        end,
      })
      vim.tbl_map(attach, vim.api.nvim_list_bufs())
    end,
  },
}
