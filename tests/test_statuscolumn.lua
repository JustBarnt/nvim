local H = dofile("tests/helpers.lua")

local eq = MiniTest.expect.equality
local child = MiniTest.new_child_neovim()

local T = MiniTest.new_set {
  hooks = {
    pre_case = function()
      H.start(child)
      -- 20 lines; a function from line 5 to 7, so a fold starts at 5.
      child.lua([[
        local lines = vim.tbl_map(function(i) return "local a" .. i .. " = " .. i end, vim.fn.range(1, 20))
        lines[5], lines[7] = "local function f()", "end"
        local file = vim.fn.tempname() .. ".lua"
        vim.fn.writefile(lines, file)
        vim.cmd.edit(file)
        vim.wo.foldlevel = 99
      ]])
    end,
    post_once = child.stop,
  },
}

--- The column drawn for `lnum`, split into its slots by display width: debugger, sign, number (trimmed), right.
---@param lnum integer
---@return { dap: string, sign: string, number: string, right: string }
local function column(lnum)
  return child.lua(
    [[
    local lnum = ...
    vim.cmd.redraw()
    local str = vim.api.nvim_eval_statusline(vim.wo.statuscolumn, { use_statuscol_lnum = lnum }).str
    -- Characters by display cell, so a 2-cell icon counts as both of its cells.
    local cells, chars = {}, vim.fn.split(str, "\\zs")
    for _, ch in ipairs(chars) do
      table.insert(cells, ch)
      for _ = 2, vim.fn.strdisplaywidth(ch) do table.insert(cells, "") end
    end
    local function part(from, to) return vim.trim(table.concat(vim.list_slice(cells, from, to))) end
    return { dap = part(1, 2), sign = part(3, 4), number = part(5, #cells - 2), right = part(#cells - 1, #cells) }
  ]],
    { lnum }
  )
end

T["the terminal uses this column, VSNeo none"] = function()
  eq(child.lua_get("vim.o.statuscolumn"), "%!v:lua.Utils.statuscolumn.get()")
  H.start(child, { vsneo = true })
  eq(child.lua_get("vim.o.statuscolumn"), "")
end

T["a breakpoint and a diagnostic on one line both show, the breakpoint first"] = function()
  local result = child.lua([[
    vim.api.nvim_win_set_cursor(0, { 3, 0 })
    require("dap").toggle_breakpoint()
    local ns = vim.api.nvim_create_namespace("test")
    vim.diagnostic.set(ns, 0, { { lnum = 2, col = 0, message = "x", severity = vim.diagnostic.severity.ERROR } })
    local diag = vim.api.nvim_buf_get_extmarks(0, -1, { 2, 0 }, { 2, -1 }, { details = true, type = "sign" })
    local diag_text
    for _, m in ipairs(diag) do
      if (m[4].sign_hl_group or ""):find("DiagnosticSign") then diag_text = vim.trim(m[4].sign_text) end
    end
    return { breakpoint = vim.trim(vim.fn.sign_getdefined("DapBreakpoint")[1].text), diagnostic = diag_text }
  ]])
  eq(result.diagnostic ~= nil, true)
  local col = column(3)
  eq({ col.dap, col.sign }, { result.breakpoint, result.diagnostic })
end

T["the line number: relative, the cursor's line absolute"] = function()
  child.lua("vim.api.nvim_win_set_cursor(0, { 3, 0 })")
  eq(column(3).number, "3")
  eq(column(10).number, "7")
end

T["an open fold's start shows its icon, a closed fold the closed one"] = function()
  local fill = child.lua_get("vim.opt.fillchars:get()")
  eq(column(5).right, fill.foldopen)
  eq(column(6).right, "")
  child.lua("vim.cmd('5foldclose')")
  eq(column(5).right, fill.foldclose)
end

T["git signs show on the right, a fold icon above them"] = function()
  child.lua([[
    local ns = vim.api.nvim_create_namespace("test_git")
    for _, row in ipairs { 1, 4 } do
      vim.api.nvim_buf_set_extmark(0, ns, row, 0, { sign_text = "▎", sign_hl_group = "MiniDiffSignAdd" })
    end
  ]])
  eq(column(2).right, "▎")
  eq(column(5).right, child.lua_get("vim.opt.fillchars:get().foldopen"))
end

T["a letter mark shows in the sign slot, above a diagnostic"] = function()
  child.lua([[
    vim.api.nvim_win_set_cursor(0, { 2, 0 })
    vim.cmd("mark a")
    local ns = vim.api.nvim_create_namespace("test")
    vim.diagnostic.set(ns, 0, { { lnum = 1, col = 0, message = "x", severity = vim.diagnostic.severity.ERROR } })
  ]])
  eq(column(2).sign, "a")
end

return T
