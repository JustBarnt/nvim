-- How the config uses slnview.nvim: its Snacks sources with this config's settings over them, and the keys. What the
-- solution view and pickers do is tested in the plugin's own repo.
local H = dofile("tests/helpers.lua")

local eq = MiniTest.expect.equality

local child = MiniTest.new_child_neovim()
local T = MiniTest.new_set {
  hooks = {
    pre_case = function()
      H.start(child)
    end,
    post_once = child.stop,
  },
}

T["sources: the plugin's, with the line count preview, ignored files and A over them"] = function()
  eq(
    child.lua([[
      local sources = Snacks.config.picker.sources
      return {
        explorer = {
          ignored = sources.explorer.ignored,
          keys = sources.explorer.win.list.keys,
          add_dotnet = type(sources.explorer.actions.explorer_add_dotnet),
          toggle = type(sources.explorer.actions.solution_toggle_mode),
        },
        -- One function, this config's preview, for the plugin's sources and Snacks' own.
        previews = sources.solution_files.preview == sources.files.preview
          and sources.solution_grep.preview == sources.files.preview,
      }
    ]]),
    {
      explorer = {
        ignored = true,
        keys = { A = "explorer_add_dotnet", S = "solution_toggle_mode", gs = "solution_choose" },
        add_dotnet = "function",
        toggle = "function",
      },
      previews = true,
    }
  )
end

T["keys: <leader>ff, g/ and <leader>sw run the plugin's pickers"] = function()
  eq(
    child.lua([[
      return vim.tbl_map(function(lhs)
        return vim.fn.maparg(lhs, "n", false, true).rhs
      end, { "<leader>ff", "g/", "<leader>sw" })
    ]]),
    { "<Plug>(SlnviewFiles)", "<Plug>(SlnviewGrep)", "<Plug>(SlnviewGrepWord)" }
  )
end

return T
