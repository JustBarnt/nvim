-- Runs the test files side by side: nvim --headless --clean -l tests/run.lua, from the repo root.
-- scripts/check.ps1 starts it. Each file runs in its own Neovim (tests/minit.lua, as a sequential run does), up to
-- NVIM_TEST_JOBS at a time. mini.test runs a file's cases in turn and each child.lua() call blocks, so one process
-- can't run two cases at once: the parallelism is processes, and vim.async only keeps the pool.
--
-- Reads the same environment as tests/minit.lua (NVIM_TEST_FILES, NVIM_TEST_FILTER), plus NVIM_TEST_JOBS (default 8:
-- each worker starts child Neovims of its own, so more than half the CPUs ran slower). Prints each file's results when
-- it finishes, then a summary. Exits 1 when a file fails, times out, or no case matched -File and -Filter.

local async = vim.async
local root = vim.fs.normalize(vim.fn.getcwd())
local jobs = math.max(1, tonumber(vim.env.NVIM_TEST_JOBS or "") or 8)
-- Per file. The longest file takes about 30 s under a full pool, so this only catches a hang.
local timeout_ms = 180000
local timings_path = root .. "/.tests/timings.json"

---@param text string
local function say(text)
  io.stdout:write(text)
  io.stdout:flush()
end

-- The files to run, as paths from the repo root: NVIM_TEST_FILES (;-separated), or every test file, as mini.test
-- collects them.
local files = vim.split(vim.env.NVIM_TEST_FILES or "", ";", { trimempty = true })
if #files == 0 then
  for _, path in ipairs(vim.fn.globpath(root, "tests/**/test_*.lua", false, true)) do
    table.insert(files, vim.fs.relpath(root, vim.fs.normalize(path)))
  end
end

-- Seconds each file took last time. The longest start first, so the pool doesn't end waiting on one long file that
-- started late; a file with no time yet counts as the longest.
---@type table<string, number>
local timings = {}
do
  local file = io.open(timings_path, "r")
  if file then
    local ok, decoded = pcall(vim.json.decode, file:read("*a"))
    file:close()
    if ok and type(decoded) == "table" then
      timings = decoded
    end
  end
end
table.sort(files, function(a, b)
  return (timings[a] or math.huge) > (timings[b] or math.huge)
end)

-- Each running worker holds a slot. A slot is its own state folder (shada, logs, lazy.nvim's state), so two children
-- never write one file at once. tests/minit.lua reads it from NVIM_TEST_STATE.
local free_slots = {}
for slot = jobs, 1, -1 do
  table.insert(free_slots, slot)
end

---@class tests.run.Result
---@field file string
---@field code integer
---@field seconds number
---@field cases integer
---@field output string
---@field timed_out? boolean

--- Runs one test file in its own Neovim and returns how it went.
---@param file string
---@return tests.run.Result
local function run_file(file)
  local slot = table.remove(free_slots)
  local start = vim.uv.hrtime()
  local worker = async.run(function()
    return async.await(3, vim.system, {
      vim.v.progpath,
      "--headless",
      "--noplugin",
      "-u",
      "tests/minit.lua",
      "-c",
      "lua MiniTest.run()",
    }, {
      cwd = root,
      text = true,
      env = {
        NVIM_TEST_FILES = file,
        NVIM_TEST_STATE = root .. "/.tests/xdg/state-" .. slot,
        -- Most files match no case of a -Filter: that worker passes, and this runner fails only when none matched.
        NVIM_TEST_ALLOW_EMPTY = "1",
      },
    })
  end)
  -- When time runs out, vim.async.timeout closes the worker task, and closing it stops that Neovim. Its own child
  -- Neovims can outlive it: Windows doesn't stop a process's children with it.
  local ok, result = async.pawait(async.run(async.timeout, timeout_ms, worker))
  table.insert(free_slots, slot)
  local seconds = (vim.uv.hrtime() - start) / 1e9
  if not ok then
    local timed_out = tostring(result):find("timeout", 1, true) ~= nil
    local output = timed_out and "" or ("Could not start Neovim: " .. tostring(result))
    return { file = file, code = 1, seconds = seconds, cases = 0, output = output, timed_out = timed_out }
  end
  -- tests/minit.lua ends a worker's output with its case count, for this runner only.
  local output = result.stdout or ""
  local cases = tonumber(output:match("NVIM_TEST_CASES (%d+)")) or 0
  output = output:gsub("\n?NVIM_TEST_CASES %d+\n?", "")
  return { file = file, code = result.code, seconds = seconds, cases = cases, output = vim.trim(output) }
end

local start = vim.uv.hrtime()
say(("Running %d test file(s), %d at a time\n\n"):format(#files, jobs))

local main = async.run(function()
  local limit = async.semaphore(jobs)
  local tasks = {}
  for _, file in ipairs(files) do
    table.insert(
      tasks,
      async.run(function()
        return limit:with(function()
          return run_file(file)
        end)
      end)
    )
  end
  ---@type tests.run.Result[]
  local results = {}
  -- In the order they finish, so a long file doesn't hold back the results of the short ones.
  for task in async.iter(tasks) do
    local result = async.await(task) ---@type tests.run.Result
    table.insert(results, result)
    if result.timed_out then
      say(("%s: timed out after %d s\n"):format(result.file, timeout_ms / 1000))
    elseif result.code ~= 0 then
      -- mini.test's whole report: the failures with expected and actual values.
      say(("\n%s (%.1f s)\n%s\n\n"):format(result.file, result.seconds, result.output))
    elseif result.cases > 0 then
      -- A pass is one line: the file's row of o's as mini.test prints it, each o wrapped in colour codes.
      local row = result.output:match("[^\n]*%.lua: [^\n]*") or result.file
      say(("%s  %.1f s\n"):format(row, result.seconds))
    end
  end
  return results
end)

local ok, results = main:pwait()
if not ok then
  -- CTRL-C: closing the pool stops the workers it is waiting on.
  main:close()
  vim.wait(5000, function()
    return main:completed()
  end)
  say("\nInterrupted: " .. tostring(results) .. "\n")
  os.exit(1)
end

local failed, cases = {}, 0
for _, result in ipairs(results) do
  cases = cases + result.cases
  if result.code ~= 0 then
    table.insert(failed, result.file)
  end
  if not result.timed_out then
    timings[result.file] = math.floor(result.seconds * 10 + 0.5) / 10
  end
end
pcall(vim.fn.writefile, { vim.json.encode(timings) }, timings_path)

say(("\n%d file(s), %d case(s), %.1f s\n"):format(#results, cases, (vim.uv.hrtime() - start) / 1e9))
if #failed > 0 then
  table.sort(failed)
  say(("Failed: %s\n"):format(table.concat(failed, ", ")))
  os.exit(1)
end
if cases == 0 then
  say("No test case matched -File and -Filter.\n")
  os.exit(1)
end
