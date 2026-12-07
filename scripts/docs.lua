-- The documentation's generator: `check` says what is stale, `write` makes it current, `undocumented` lists the
-- functions in lua/utils/ with no description.
--   nvim --headless --clean -l scripts/docs.lua check
--   nvim --headless --clean -l scripts/docs.lua write
--   nvim --headless --clean -l scripts/docs.lua undocumented
-- check.ps1's `docs` check runs the first; `pwsh scripts/check.ps1 -Only docs -Fix` the second.
-- Exits 1 when check finds a problem or write can't build the docs.

local root = vim.fs.normalize(vim.fs.dirname(vim.fs.dirname(vim.fn.fnamemodify(_G.arg[0], ":p"))))
local generate = dofile(root .. "/scripts/docs/generate.lua")
local mode = _G.arg[1]

if mode == "check" then
  local problems, notes = generate.check(root)
  for _, p in ipairs(problems) do
    io.stdout:write(p, "\n")
  end
  if #notes > 0 then
    io.stdout:write(
      ("note: %d function(s) in lua/utils/ have no description (`nvim --headless --clean -l scripts/docs.lua undocumented` lists them)\n"):format(
        #notes
      )
    )
  end
  if #problems > 0 then
    io.stdout:write(
      ("%d problem(s); `pwsh scripts/check.ps1 -Only docs -Fix` rewrites what is generated.\n"):format(#problems)
    )
    os.exit(1)
  end
elseif mode == "write" then
  local errors, written, removed = generate.write(root)
  for _, e in ipairs(errors) do
    io.stdout:write(e, "\n")
  end
  if #errors > 0 then
    io.stdout:write("Nothing written.\n")
    os.exit(1)
  end
  io.stdout:write(("%d file(s) written, %d removed\n"):format(#written, #removed))
elseif mode == "undocumented" then
  for _, n in ipairs(generate.build(root, { keymaps = false }).notes) do
    io.stdout:write(n, "\n")
  end
else
  io.stdout:write("usage: nvim --headless --clean -l scripts/docs.lua check|write|undocumented\n")
  os.exit(2)
end
