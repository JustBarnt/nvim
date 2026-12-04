-- Focus mode's editor side (lua/utils/focus.lua): extmarks, the toggle, insert mode, the colour, and the hosts.
local H = dofile("tests/helpers.lua")

local eq = MiniTest.expect.equality
local child = MiniTest.new_child_neovim()

local union = {
  "local function union(set, other)",
  "  local orig_len = #set",
  "  for _, el in ipairs(other) do",
  "    table.insert(set, el)",
  "  end",
  "  return orig_len ~= #set",
  "end",
}

local T = MiniTest.new_set {
  hooks = {
    pre_case = function()
      H.start(child)
      child.lua(
        [[
        vim.api.nvim_buf_set_lines(0, 0, -1, false, ...)
        vim.bo.filetype = "lua"
        _G.notes = {}
        vim.notify = function(msg) table.insert(_G.notes, msg) end
      ]],
        { union }
      )
    end,
    post_once = child.stop,
  },
}

--- Puts the cursor on (line, col), 1-based line and 0-based column, and runs the update directly.
local function focus_at(line, col)
  child.lua("vim.api.nvim_win_set_cursor(0, { ... })", { line, col })
  child.lua("Utils.focus.update(vim.api.nvim_get_current_buf())")
end

--- The focus extmarks in the current buffer, by highlight group.
local function marks()
  return child.lua_get([[(function()
    local counts = {}
    for _, m in ipairs(vim.api.nvim_buf_get_extmarks(0, Utils.focus.namespace, 0, -1, { details = true })) do
      counts[m[4].hl_group] = (counts[m[4].hl_group] or 0) + 1
    end
    return counts
  end)()]])
end

T["on orig_len: four parts fade, both occurrences highlight"] = function()
  focus_at(2, 8)
  -- other, the for header and its end, table.insert: four ranges.
  eq(marks(), { DataFlowDim = 4, LspReferenceText = 2 })
end

T["a cursor move recomputes after the delay, not before"] = function()
  child.lua([[
    vim.api.nvim_win_set_cursor(0, { 2, 8 })
    vim.api.nvim_exec_autocmds("CursorMoved", { buffer = 0 })
  ]])
  eq(marks(), {})
  vim.uv.sleep(child.lua_get("Utils.focus.delay") + 150)
  eq(marks(), { DataFlowDim = 4, LspReferenceText = 2 })
end

T["on a keyword or outside a variable, nothing fades"] = function()
  focus_at(2, 8)
  focus_at(1, 2) -- `local`
  eq(marks(), {})
end

T["the toggle clears everything and stops updates; on again, it comes back"] = function()
  focus_at(2, 8)
  child.lua("Utils.focus.toggle()")
  eq(marks(), {})
  focus_at(2, 8)
  eq(marks(), {})
  child.lua("Utils.focus.toggle()")
  eq(marks(), { DataFlowDim = 4, LspReferenceText = 2 })
  eq(child.lua_get("_G.notes"), { "Focus mode off", "Focus mode on" })
end

-- Real keys, not a fired InsertEnter: a recompute still pending from the setup must also see insert mode and stay out.
T["insert mode clears the fading, leaving it brings it back"] = function()
  focus_at(2, 8)
  child.type_keys("a")
  vim.uv.sleep(child.lua_get("Utils.focus.delay") + 150)
  eq(marks(), {})
  child.type_keys("<Esc>")
  vim.uv.sleep(child.lua_get("Utils.focus.delay") + 150)
  eq(marks().DataFlowDim ~= nil, true)
end

T["only in filetypes with rules"] = function()
  child.lua([[vim.bo.filetype = "text"]])
  focus_at(2, 8)
  eq(marks(), {})
end

T["the faded colour is blended from Normal and follows the colorscheme"] = function()
  eq(child.lua_get("Utils.focus.blend(0xffffff, 0x000000, 0.4)"), "#666666")
  child.lua([[
    vim.api.nvim_set_hl(0, "Normal", { fg = "#ffffff", bg = "#000000" })
    vim.api.nvim_exec_autocmds("ColorScheme", {})
  ]])
  eq(child.lua_get([[vim.api.nvim_get_hl(0, { name = "DataFlowDim" }).fg]]), 0x666666)
end

T["<leader>uf toggles it, in the terminal only"] = function()
  eq(child.lua_get([[vim.fn.maparg("<leader>uf", "n", false, true).desc]]), "Toggle: Focus Mode")
  H.start(child, { vsneo = true })
  eq(child.lua_get([[vim.fn.maparg("<leader>uf", "n")]]), "")
  eq(child.lua_get([[pcall(vim.api.nvim_get_autocmds, { group = "barnt/focus" })]]), false)
end

return T
