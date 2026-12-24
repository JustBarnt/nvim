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

-- The fitting rule, as a pure function: widths in, names out. No statusline is drawn.
T["fit"] = MiniTest.new_set()

local fit = dofile("lua/utils/statusline.lua").fit

---@param shown table<string, boolean>
local function names(shown)
  local list = vim.tbl_keys(shown)
  table.sort(list)
  return list
end

-- Three 10-wide components: 30 + 2 spaces between + 2 for the %= gaps = 34 columns.
local three = {
  { name = "a", score = 90, width = 10 },
  { name = "b", score = 50, width = 10 },
  { name = "c", score = 70, width = 10 },
}

T["fit"]["everything fits"] = function()
  eq(names(fit(three, 34)), { "a", "b", "c" })
end

T["fit"]["the lowest score drops first"] = function()
  eq(names(fit(three, 33)), { "a", "c" })
  eq(names(fit(three, 22)), { "a" })
end

T["fit"]["on a tie the rightmost drops"] = function()
  local tie = {
    { name = "left", score = 50, width = 10 },
    { name = "middle", score = 50, width = 10 },
    { name = "right", score = 50, width = 10 },
  }
  eq(names(fit(tie, 33)), { "left", "middle" })
end

T["fit"]["an empty component takes no space"] = function()
  local items = {
    { name = "a", score = 90, width = 10 },
    { name = "empty", score = 10, width = 0 },
    { name = "c", score = 70, width = 10 },
  }
  -- 20 + 1 space + 2 = 23: fits only if "empty" adds neither width nor a space.
  eq(names(fit(items, 23)), { "a", "c" })
end

T["components"] = MiniTest.new_set {
  hooks = {
    pre_case = function()
      H.start(child)
    end,
  },
}

---@param name string
---@return string? text of the component, nil when it shows nothing
local function component(name)
  return child.lua_get(
    [[(function(name)
      local segments = require("utils.statusline").components[name]()
      if not segments then return vim.NIL end
      return table.concat(vim.tbl_map(function(s) return s.text end, segments))
    end)(...)]],
    { name }
  )
end

T["components"]["macro only while recording"] = function()
  eq(component("macro"), vim.NIL)
  child.type_keys("qa")
  eq(component("macro"), "@a")
  child.type_keys("q")
  eq(component("macro"), vim.NIL)
end

T["components"]["branch: gitsigns' in git, the SVN branch and mini.diff's counts in SVN, nothing elsewhere"] = function()
  eq(component("branch"), vim.NIL)
  child.lua([[vim.b.svnsigns_branch = "feature-x"; vim.b.minidiff_summary = { add = 2, change = 0, delete = 1 }]])
  eq(component("branch"):match("feature%-x.*$"), "feature-x +2 -1")
  child.lua([[vim.b.gitsigns_head = "main"; vim.b.gitsigns_status_dict = { added = 1, changed = 3, removed = 0 }]])
  eq(component("branch"):match("main.*$"), "main +1 ~3")
end

T["components"]["selection only in visual mode"] = function()
  -- unix: wordcount() counts a line break by fileformat, so on Windows' default dos it would be two characters.
  child.lua([[vim.bo.fileformat = "unix"; vim.api.nvim_buf_set_lines(0, 0, -1, false, { "one", "two", "three" })]])
  eq(component("selection"), vim.NIL)
  child.type_keys("vj")
  eq(component("selection"), "2 lines 5 chars")
  child.type_keys("<Esc>")
end

T["components"]["format only when unusual"] = function()
  child.lua([[vim.bo.fileformat = "unix"; vim.bo.bomb = false]])
  eq(component("format"), vim.NIL)
  child.lua([[vim.bo.fileformat = "dos"]])
  eq(component("format"), "CRLF")
end

--- A C++ file in a solution whose configuration is remembered, in a temporary folder, opened in the child. The
--- store is a file of its own, so the real remembered choices are never read or changed.
---@return string root
local function cpp_in_solution()
  local root = child.lua_get([[(function()
    local root = vim.fs.normalize(vim.fn.tempname())
    vim.fn.mkdir(root .. "/src", "p")
    vim.fn.writefile({}, root .. "/app.sln")
    vim.fn.writefile({ "int main() {}" }, root .. "/src/main.cpp")
    local vcx = require("utils.vcxproj")
    vcx.store_file = root .. "/configs.json"
    vcx.remember(root .. "/app.sln", "Debug|Win32")
    return root
  end)()]])
  child.cmd("edit " .. root .. "/src/main.cpp")
  return root
end

T["components"]["build: the C++ configuration; nothing elsewhere"] = function()
  eq(component("build"), vim.NIL)
  local root = cpp_in_solution()
  eq(component("build"), "Debug|Win32")
  child.cmd("edit " .. root .. "/configs.json")
  eq(component("build"), vim.NIL)
end

T["components"]["build: a click on it calls utils.vcxproj's click"] = function()
  cpp_in_solution()
  child.lua([[
    _G.clicked = 0
    require("utils.vcxproj").click = function() _G.clicked = _G.clicked + 1 end
    vim.o.laststatus = 3
    vim.cmd.redrawstatus()
  ]])
  -- The label's screen row and column, read off the drawn statusline (the row above the command line).
  local pos = child.lua_get([[(function()
    local row = vim.o.lines - vim.o.cmdheight
    local line = {}
    for c = 1, vim.o.columns do
      line[c] = vim.fn.screenstring(row, c)
    end
    return { row, table.concat(line):find("Debug|Win32", 1, true) }
  end)()]])
  local row, col = pos[1], pos[2]
  eq(type(col), "number")
  child.api.nvim_input_mouse("left", "press", "", 0, row - 1, col - 1)
  child.api.nvim_input_mouse("left", "release", "", 0, row - 1, col - 1)
  eq(child.lua_get("_G.clicked"), 1)
end

T["components"]["the whole line fits the screen"] = function()
  child.lua([[vim.api.nvim_buf_set_lines(0, 0, -1, false, { "x" })]])
  local width = child.lua_get([[vim.api.nvim_eval_statusline(require("utils.statusline").render(), {}).width]])
  eq(width <= child.lua_get("vim.o.columns"), true)
end

T["vsneo does not set it"] = function()
  H.start(child, { vsneo = true })
  eq(child.lua_get([[vim.o.statusline:find("utils.statusline", 1, true) == nil]]), true)
  eq(child.lua_get("vim.o.laststatus"), 3)
end

T["terminal sets it and the colorscheme"] = function()
  H.start(child)
  eq(child.lua_get([[vim.o.statusline:find("utils.statusline", 1, true) ~= nil]]), true)
  eq(child.lua_get("vim.g.colors_name"), "stormy-night")
end

T["lsp keys open snacks pickers"] = function()
  H.start(child)
  child.lua([[
    _G.picked = {}
    Snacks.picker = setmetatable({}, { __index = function(_, name)
      return function() table.insert(_G.picked, name) end
    end })
    Utils.lsp.set_keymaps(0, "lua_ls")
    for _, lhs in ipairs({ "gd", "gD", "grr", "gri", "grt", "grc", "gro", "grs" }) do
      vim.fn.maparg(lhs, "n", false, true).callback()
    end
  ]])
  eq(child.lua_get("_G.picked"), {
    "lsp_definitions",
    "lsp_declarations",
    "lsp_references",
    "lsp_implementations",
    "lsp_type_definitions",
    "lsp_incoming_calls",
    "lsp_outgoing_calls",
    "lsp_symbols",
  })
end

T["terminals"] = MiniTest.new_set {
  hooks = {
    pre_case = function()
      H.start(child)
      -- Record what the terminal keys ask snacks for, without starting a shell.
      child.lua([[
        _G.opened = {}
        Snacks.terminal.toggle = function(cmd, opts)
          table.insert(_G.opened, { cmd = cmd, cwd = opts.cwd, position = opts.win.position, auto_close = opts.auto_close })
        end
      ]])
    end,
  },
}

---@param lhs string
local function press(lhs)
  child.lua("vim.fn.maparg(..., 'n', false, true).callback()", { lhs })
  return child.lua_get("_G.opened[#_G.opened]")
end

T["terminals"]["each key opens its kind, closing when its shell exits"] = function()
  eq(press("<leader>tt").position, "bottom")
  eq(press("<leader>tf").position, "float")
  eq(press("<leader>tv").position, "right")
  local pwsh = press("<leader>tp")
  eq({ pwsh.cmd, pwsh.position, pwsh.auto_close }, { { "pwsh" }, "bottom", true })
end

T["terminals"]["project root, or the current folder"] = function()
  child.lua("vim.cmd.edit(...)", { H.root .. "/lua/utils/clangd.lua" })
  child.cmd("cd " .. H.root .. "/lua")
  eq(vim.fs.normalize(press("<leader>tt").cwd), H.root)
  eq(vim.fs.normalize(press("<leader>tT").cwd), H.root .. "/lua")
end

T["terminals"]["<C-/> inside a terminal hides it instead of opening another"] = function()
  child.lua([[
    vim.cmd("botright split")
    vim.bo.filetype = "snacks_terminal"
    _G.windows = #vim.api.nvim_list_wins()
    vim.fn.maparg("<C-/>", "t", false, true).callback()
  ]])
  eq(child.lua_get("#vim.api.nvim_list_wins()"), child.lua_get("_G.windows") - 1)
  eq(child.lua_get("#_G.opened"), 0)
end

-- Keys declared in plugin specs (lazy.nvim's `keys`) all have a desc, so which-key can name them.
T["plugin keys have a desc"] = function()
  H.start(child)
  local missing = child.lua_get([[(function()
    local missing = {}
    for name, plugin in pairs(require("lazy.core.config").spec.plugins) do
      if type(plugin.keys) == "table" then
        for _, key in ipairs(plugin.keys) do
          if type(key) == "table" and not key.desc then
            table.insert(missing, name .. " " .. tostring(key[1]))
          end
        end
      end
    end
    return missing
  end)()]])
  eq(missing, {})
end

return T
