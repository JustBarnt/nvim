local H = dofile("tests/helpers.lua")

local eq = MiniTest.expect.equality
local child = MiniTest.new_child_neovim()

local T = MiniTest.new_set {
  hooks = {
    pre_case = function()
      H.start(child)
      -- Fake formatters written in Lua (conform runs config.format), so no external tool is needed.
      child.lua([[
        local conform = require("conform")
        conform.formatters.fake_upper = {
          format = function(_, _, lines, callback)
            callback(nil, vim.tbl_map(string.upper, lines))
          end,
        }
        conform.formatters.fake_broken = {
          format = function(_, _, _, callback)
            callback("boom")
          end,
        }
        conform.formatters_by_ft.fakeft = { "fake_upper" }
        conform.formatters_by_ft.brokenft = { "fake_broken" }
        vim.api.nvim_buf_set_lines(0, 0, -1, false, { "log line", "<a>", "<b>", "log line" })
        -- Close the undo block (:help undo-break). Neovim starts a new one only when it waits for typed input, so
        -- under load these lines and the test's first change could share one, and `u` would undo both.
        vim.bo.undolevels = vim.bo.undolevels
        _G.notes = {}
        vim.notify = function(msg) table.insert(_G.notes, msg) end
      ]])
    end,
    post_once = child.stop,
  },
}

local function lines()
  return child.lua_get("vim.api.nvim_buf_get_lines(0, 0, -1, false)")
end

T["formats only the range, as one undo step"] = function()
  child.cmd("2,3FormatAs fakeft")
  eq(lines(), { "log line", "<A>", "<B>", "log line" })
  child.type_keys("u")
  eq(lines(), { "log line", "<a>", "<b>", "log line" })
end

T["a formatter error leaves the lines and says why"] = function()
  child.cmd("2,3FormatAs brokenft")
  eq(lines(), { "log line", "<a>", "<b>", "log line" })
  eq(child.lua_get("#_G.notes"), 1)
  eq(child.lua_get([[_G.notes[1]:find("boom", 1, true) ~= nil]]), true)
end

T["the picker offers filetypes that have a formatter"] = function()
  local fts = child.lua_get("Utils.format.filetypes()")
  eq(vim.list_contains(fts, "fakeft"), true)
  eq(vim.list_contains(fts, "xml"), true)
  eq(vim.list_contains(fts, "go"), false)
end

T["the picker's choice is used"] = function()
  child.lua([[vim.ui.select = function(_, _, on_choice) on_choice("fakeft") end]])
  child.cmd("2,3FormatAs")
  eq(lines(), { "log line", "<A>", "<B>", "log line" })
end

T["the scratch buffer is gone and started no language server"] = function()
  local before = child.lua_get("#vim.api.nvim_list_bufs()")
  child.cmd("2,3FormatAs fakeft")
  eq(child.lua_get("#vim.api.nvim_list_bufs()"), before)
  eq(child.lua_get("#vim.lsp.get_clients()"), 0)
end

T["grF and grf exist in visual mode"] = function()
  eq(child.lua_get([[vim.fn.maparg("grF", "x", false, true).desc]]), "Format selection as a filetype")
  eq(child.lua_get([[vim.fn.maparg("grf", "x", false, true).desc]]), "Format buffer or selection")
end

return T
