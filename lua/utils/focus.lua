-- Focus mode: fades the parts of a function that neither feed nor are fed by the value under the cursor, so the code
-- that matters stands out. The analysis is lua/utils/dataflow.lua; this is the editor side. On by default in every
-- filetype the analysis supports; <leader>uf toggles it everywhere. Terminal only: Visual Studio draws text in VSNeo.

---@class utils.focus
local M = {}

M.enabled = true
-- How long the cursor rests before the fading is recomputed, in ms. A timer of its own: 'updatetime' stays as it is.
M.delay = 100
-- How much of the text colour the faded text keeps, blended toward the background.
M.alpha = 0.4

local ns = vim.api.nvim_create_namespace("barnt/focus")
---@type table<integer, uv.uv_timer_t>
local timers = {}

--- A colour from nvim_get_hl (0xRRGGBB) split into its channels, to blend each one separately.
---@param hex integer
---@return integer r, integer g, integer b
local function rgb(hex)
  return bit.rshift(bit.band(hex, 0xFF0000), 16), bit.rshift(bit.band(hex, 0x00FF00), 8), bit.band(hex, 0x0000FF)
end

--- `fg` moved toward `bg`: alpha 1 is fg, 0 is bg.
---@param fg integer
---@param bg integer
---@param alpha number
---@return string
function M.blend(fg, bg, alpha)
  local fr, fg_, fb = rgb(fg)
  local br, bg_, bb = rgb(bg)
  local function mix(f, b)
    return math.floor(f * alpha + b * (1 - alpha) + 0.5)
  end
  return string.format("#%02x%02x%02x", mix(fr, br), mix(fg_, bg_), mix(fb, bb))
end

--- DataFlowDim from the colorscheme's Normal. Without colours in Normal (a terminal's defaults), Comment's look.
function M.set_highlight()
  local normal = vim.api.nvim_get_hl(0, { name = "Normal", link = false })
  if normal.fg and normal.bg then
    vim.api.nvim_set_hl(0, "DataFlowDim", { fg = M.blend(normal.fg, normal.bg, M.alpha) })
  else
    vim.api.nvim_set_hl(0, "DataFlowDim", { link = "Comment" })
  end
end

--- Removes the buffer's fading. Does nothing for a buffer that no longer exists, as a scheduled call can outlive it.
---@param buf integer
function M.clear(buf)
  if vim.api.nvim_buf_is_valid(buf) then
    vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  end
end

--- Replaces the buffer's fading with `result` in one step, so nothing flickers in between. nil clears it.
---@param buf integer
---@param result utils.dataflow.Result?
function M.render(buf, result)
  M.clear(buf)
  if not result then
    return
  end
  -- Above Treesitter (100) and semantic tokens (125): only the foreground is set, so bold or italic stay.
  for _, r in ipairs(result.faded) do
    pcall(vim.api.nvim_buf_set_extmark, buf, ns, r[1], r[2], {
      end_row = r[3],
      end_col = r[4],
      hl_group = "DataFlowDim",
      priority = 1000,
    })
  end
  for _, r in ipairs(result.occurrences) do
    pcall(vim.api.nvim_buf_set_extmark, buf, ns, r[1], r[2], {
      end_row = r[3],
      end_col = r[4],
      hl_group = "LspReferenceText",
      priority = 1001,
    })
  end
end

--- Recomputes the fading for the cursor in the current window, if `buf` is still the one shown there. The analysis
--- runs now, on the cursor as it is now, so a result can never belong to an older position.
---@param buf integer
function M.update(buf)
  if not M.enabled or not vim.api.nvim_buf_is_valid(buf) or vim.api.nvim_get_current_buf() ~= buf then
    return
  end
  if vim.api.nvim_get_mode().mode ~= "n" then
    return
  end
  if not Utils.dataflow.supports(buf) then
    M.clear(buf)
    return
  end
  local cursor = vim.api.nvim_win_get_cursor(0)
  local ok, result = pcall(Utils.dataflow.analyze, buf, cursor[1] - 1, cursor[2])
  if not ok then
    -- Once per session: a bug in the analysis shouldn't repeat on every cursor move.
    vim.notify_once("Focus mode: " .. tostring(result), vim.log.levels.WARN)
    result = nil
  end
  M.render(buf, result)
end

--- Runs update once the cursor has rested for M.delay. Each call restarts the wait.
---@param buf integer
function M.schedule(buf)
  if not M.enabled then
    return
  end
  local timer = timers[buf]
  if not timer then
    timer = assert(vim.uv.new_timer())
    timers[buf] = timer
  end
  timer:stop()
  timer:start(
    M.delay,
    0,
    vim.schedule_wrap(function()
      M.update(buf)
    end)
  )
end

--- Turns focus mode off or on in every buffer.
function M.toggle()
  M.enabled = not M.enabled
  if M.enabled then
    M.update(vim.api.nvim_get_current_buf())
  else
    for buf, timer in pairs(timers) do
      timer:stop()
      M.clear(buf)
    end
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      M.clear(buf)
    end
  end
  vim.notify("Focus mode " .. (M.enabled and "on" or "off"), vim.log.levels.INFO)
end

--- The faded colour, and the autocmds: recompute when the cursor rests or the text changes, clear in insert mode
--- and when leaving the buffer, and drop a wiped buffer's timer. Called from init.lua in the terminal only.
function M.setup()
  M.set_highlight()
  local group = vim.api.nvim_create_augroup("barnt/focus", { clear = true })
  vim.api.nvim_create_autocmd("ColorScheme", {
    group = group,
    desc = "Focus mode: recompute the faded colour",
    callback = M.set_highlight,
  })
  vim.api.nvim_create_autocmd({ "CursorMoved", "TextChanged", "BufEnter", "InsertLeave" }, {
    group = group,
    desc = "Focus mode: recompute once the cursor rests",
    callback = function(args)
      M.schedule(args.buf)
    end,
  })
  -- In insert mode the tree changes under the fading; it comes back on InsertLeave.
  vim.api.nvim_create_autocmd({ "InsertEnter", "BufLeave" }, {
    group = group,
    desc = "Focus mode: clear",
    callback = function(args)
      M.clear(args.buf)
    end,
  })
  vim.api.nvim_create_autocmd("BufWipeout", {
    group = group,
    desc = "Focus mode: drop the buffer's timer",
    callback = function(args)
      local timer = timers[args.buf]
      if timer then
        timer:stop()
        timer:close()
        timers[args.buf] = nil
      end
    end,
  })
end

M.namespace = ns

return M
