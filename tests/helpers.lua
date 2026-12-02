local H = {}

H.root = vim.fs.normalize(vim.fn.getcwd())

--- Restarts the child and sources init.lua after startup, the way VSNeo sources it.
--- mini.test always starts children with --clean, so the repo goes on the runtimepath by hand.
---@param child MiniTest.child
---@param opts? { vsneo?: boolean }
function H.start(child, opts)
  opts = opts or {}
  child.restart { "-u", "NONE" }
  child.lua("vim.opt.rtp:prepend(...)", { H.root })
  if opts.vsneo then
    -- VSNeo sets g:vsneo before the config runs and provides the vsneo API. The stub accepts any call.
    child.lua([[
      vim.g.vsneo = 1
      _G.vsneo = setmetatable({}, { __index = function() return function() end end })
    ]])
  end
  child.lua("dofile(...)", { H.root .. "/init.lua" })
end

--- Names of loaded plugins, without lazy.nvim itself.
---@param child MiniTest.child
---@return string[]
function H.loaded_plugins(child)
  return child.lua_get([[
    vim.tbl_map(function(p) return p.name end, vim.tbl_filter(function(p)
      return p._.loaded ~= nil and p.name ~= "lazy.nvim"
    end, require("lazy").plugins()))
  ]])
end

return H
