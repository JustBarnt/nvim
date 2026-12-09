-- Buffer switches run in a window that can take another buffer (Utils.ui.in_main_window): from a nvim-dap-view
-- window, which sets 'winfixbuf', they failed with E1513.
---@param command string
local function cycle(command)
  return function()
    Utils.ui.in_main_window(function()
      vim.cmd(command)
    end)
  end
end

return {
  "akinsho/bufferline.nvim",
  event = "VeryLazy",
  keys = {
    { "<leader>bp", "<Cmd>BufferLineTogglePin<CR>", desc = "Toggle Pin" },
    { "<leader>bP", "<Cmd>BufferLineGroupClose ungrouped<CR>", desc = "Delete Non-Pinned Buffers" },
    { "<leader>br", "<Cmd>BufferLineCloseRight<CR>", desc = "Delete Buffers to the Right" },
    { "<leader>bl", "<Cmd>BufferLineCloseLeft<CR>", desc = "Delete Buffers to the Left" },
    { "<S-h>", cycle("BufferLineCyclePrev"), desc = "Prev Buffer" },
    { "<S-l>", cycle("BufferLineCycleNext"), desc = "Next Buffer" },
    { "[b", cycle("BufferLineCyclePrev"), desc = "Prev Buffer" },
    { "]b", cycle("BufferLineCycleNext"), desc = "Next Buffer" },
    { "[B", "<cmd>BufferLineMovePrev<cr>", desc = "Move buffer prev" },
    { "]B", "<cmd>BufferLineMoveNext<cr>", desc = "Move buffer next" },
  },
  opts = {
    ---@type bufferline.Options
    options = {
        -- stylua: ignore
        close_command = function(n) Snacks.bufdelete(n) end,
        -- stylua: ignore
        right_mouse_command = function(n) Snacks.bufdelete(n) end,
      -- bufferline's default is the string "buffer %d", run scheduled so the tabline refreshes (its issue #574).
      left_mouse_command = function(n)
        vim.schedule(function()
          Utils.ui.in_main_window(function()
            vim.cmd.buffer(n)
          end)
          vim.cmd.redrawtabline()
        end)
      end,
      diagnostics = "nvim_lsp",
      always_show_bufferline = true,
      diagnostics_indicator = function(_, _, diag)
        local icons = Utils.ui.icons.diagnostics
        local ret = (diag.error and icons.Error .. diag.error .. " " or "")
          .. (diag.warning and icons.Warn .. diag.warning or "")
        return vim.trim(ret)
      end,
      -- Keep the tabs clear of snacks' explorer sidebar (its list window, as in lua/plugins/ui/edgy.lua).
      offsets = {
        {
          filetype = "snacks_picker_list",
          text = "Explorer",
          highlight = "Directory",
          text_align = "left",
        },
      },
      -- No get_element_icon: main's returned Utils.ui.icons.ft[filetype], which only knew `octo`. Without it,
      -- bufferline asks nvim-web-devicons, which mini.icons stands in for (lua/plugins/ui/mini-icons.lua).
      move_wraps_at_ends = true,
    },
  },
  config = function(_, opts)
    require("bufferline").setup(opts)
    -- Fix bufferline when restoring a session
    vim.api.nvim_create_autocmd({ "BufAdd", "BufDelete" }, {
      callback = function()
        vim.schedule(function()
          pcall(nvim_bufferline)
        end)
      end,
    })
  end,
}
