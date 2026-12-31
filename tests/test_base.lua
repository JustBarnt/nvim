local H = dofile("tests/helpers.lua")

local eq = MiniTest.expect.equality
local child = MiniTest.new_child_neovim()

local T = MiniTest.new_set {
  hooks = {
    pre_once = function()
      H.start(child)
    end,
    post_once = child.stop,
  },
}

---@param mode string
---@param lhs string
local function has_map(mode, lhs)
  -- maparg expands <leader> itself. The wrapper is needed because `...` before other arguments is cut to one value.
  return child.lua_get(
    "(function(lhs, mode) return vim.fn.maparg(lhs, mode, false, true).lhs ~= nil end)(...)",
    { lhs, mode }
  )
end

T["options"] = MiniTest.new_set()

T["options"]["terminal"] = function()
  H.start(child)
  eq(child.lua_get("{ vim.o.number, vim.o.relativenumber, vim.o.mouse, vim.o.cmdheight }"), { true, true, "a", 1 })
end

T["options"]["vsneo"] = function()
  H.start(child, { vsneo = true })
  eq(child.lua_get("{ vim.o.number, vim.o.relativenumber, vim.o.mouse, vim.o.cmdheight }"), { false, false, "nvi", 0 })
end

T["keymaps"] = MiniTest.new_set {
  parametrize = { { "terminal" }, { "vsneo" } },
}

T["keymaps"]["from lua/user all have a desc"] = function(host)
  H.start(child, { vsneo = host == "vsneo" })
  local missing = child.lua_get([[
    vim.tbl_map(function(k) return k.lhs end, vim.tbl_filter(function(k)
      return k.source:find("/lua/user/", 1, true) ~= nil and (k.desc == nil or k.desc == "")
    end, _G.keymap_log))
  ]])
  eq(missing, {})
end

T["keymaps"]["<C-h> remaps only in vsneo"] = function(host)
  H.start(child, { vsneo = host == "vsneo" })
  -- noremap 0 means the rhs is mapped again, so it reaches VSNeo's own <C-w>h.
  eq(child.lua_get([[vim.fn.maparg("<C-h>", "n", false, true).noremap]]), host == "vsneo" and 0 or 1)
end

-- Neovim's multicursor (Q): the default <C-l> clears the cursors, but <C-l> focuses a window here, so <Esc> does.
T["keymaps"]["<Esc> clears multicursors and the search highlight"] = function(host)
  H.start(child, { vsneo = host == "vsneo" })
  child.lua([[vim.api.nvim_buf_set_lines(0, 0, -1, false, { "foo a", "foo b", "foo c" })]])
  child.type_keys("/foo<CR>")
  eq(child.lua_get("vim.v.hlsearch"), 1)
  child.type_keys("<Esc>")
  eq(child.lua_get("vim.v.hlsearch"), 0)
  -- Separately: placing cursors with {Visual}Q turns the search highlight off by itself.
  local cursors = [[#vim.api.nvim_buf_get_extmarks(0, vim.api.nvim_create_namespace("nvim.multicursor"), 0, -1, {})]]
  child.type_keys("ggVGQ")
  eq(child.lua_get(cursors), 3)
  child.type_keys("<Esc>")
  eq(child.lua_get(cursors), 0)
  -- gQ brings back the cursors <Esc> cleared.
  child.type_keys("gQ")
  eq(child.lua_get(cursors), 3)
end

T["keymaps"]["host-only keys stay in their host"] = function(host)
  H.start(child, { vsneo = host == "vsneo" })
  eq(has_map("n", "<leader>l"), host == "terminal")
  eq(has_map("n", "<leader>bb"), host == "vsneo")
end

T["vsneo keys"] = MiniTest.new_set {
  hooks = {
    pre_case = function()
      H.start(child, { vsneo = true })
    end,
  },
}

T["vsneo keys"]["a sequence waits for its next key, and Escape leaves the cursor"] = function()
  child.lua([[vim.api.nvim_buf_set_lines(0, 0, -1, false, { "abc" })]])
  child.type_keys("<Space>", "<Esc>")
  eq(child.lua_get("vim.o.timeout"), false)
  eq(child.lua_get("vim.api.nvim_win_get_cursor(0)"), { 1, 0 })
end

T["vsneo keys"]["grn renames in Visual Studio"] = function()
  eq(H.vsneo_calls_for(child, "n", "grn"), { { "cmd", "Refactor.Rename" } })
end

T["vsneo keys"]["gO opens the Seeky outline"] = function()
  eq(H.vsneo_calls_for(child, "n", "gO"), { { "seeky", "outline" } })
  eq(H.vsneo_calls_for(child, "n", "g/"), { { "seeky", "grep" } })
end

T["replace word"] = MiniTest.new_set {
  hooks = {
    pre_case = function()
      H.start(child)
      child.lua([[
        vim.api.nvim_buf_set_lines(0, 0, -1, false, { "foo bar foo", "foo" })
        vim.api.nvim_win_set_cursor(0, { 1, 0 })
        vim.ui.input = function(_, on_confirm) on_confirm("baz") end
      ]])
    end,
  },
}

T["replace word"]["replaces every match in the buffer"] = function()
  child.type_keys(" rw")
  eq(child.lua_get("vim.api.nvim_buf_get_lines(0, 0, -1, false)"), { "baz bar baz", "baz" })
end

T["replace word"]["leaves no autocmds behind"] = function()
  child.type_keys(" rw")
  child.type_keys(" rw")
  eq(child.lua_get([[#vim.api.nvim_get_autocmds { group = "barnt/replace_word" }]]), 0)
end

T["replace word"]["live count only outside vsneo"] = MiniTest.new_set {
  parametrize = { { "terminal" }, { "vsneo" } },
}

T["replace word"]["live count only outside vsneo"]["while prompting"] = function(host)
  H.start(child, { vsneo = host == "vsneo" })
  -- Count the autocmds while the prompt is open, which is when the live count would be listening.
  child.lua([[
    vim.ui.input = function(_, on_confirm)
      _G.count_autocmds = #vim.api.nvim_get_autocmds { group = "barnt/replace_word" }
      on_confirm(nil)
    end
  ]])
  child.type_keys(" rw")
  -- Terminal: one for Neovim's own prompt (CmdlineChanged), one for snacks' input buffer (TextChangedI).
  eq(child.lua_get("_G.count_autocmds"), host == "vsneo" and 0 or 2)
end

return T
