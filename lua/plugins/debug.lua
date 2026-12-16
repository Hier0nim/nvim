return {
  {
    'nvim-dap-view',
    auto_enable = true,
    on_plugin = { 'nvim-dap' },
    after = function()
      require('dap-view').setup {
        auto_toggle = true,
      }
    end,
  },
  {
    'nvim-dap',
    auto_enable = true,
    keys = {
      { '<F5>', desc = 'DAP continue / start' },
      { '<leader>db', desc = 'DAP toggle breakpoint' },
    },
    ---Configure DAP keymaps.
    after = function()
      local dap = require 'dap'

      vim.keymap.set('n', '<F5>', dap.continue, { desc = 'DAP continue / start' })
      vim.keymap.set('n', '<F10>', dap.step_over, { desc = 'DAP step over' })
      vim.keymap.set('n', '<F11>', dap.step_into, { desc = 'DAP step into' })
      vim.keymap.set('n', '<F12>', dap.step_out, { desc = 'DAP step out' })
      vim.keymap.set('n', '<leader>db', dap.toggle_breakpoint, { desc = 'DAP toggle breakpoint' })
      vim.keymap.set('n', '<leader>dB', function()
        dap.set_breakpoint(vim.fn.input 'Breakpoint condition: ')
      end, { desc = 'DAP conditional breakpoint' })
      vim.keymap.set('n', '<leader>dr', dap.repl.open, { desc = 'DAP open REPL' })
      vim.keymap.set('n', '<leader>dl', dap.run_last, { desc = 'DAP run last' })
      vim.keymap.set('n', '<leader>dx', dap.terminate, { desc = 'DAP terminate' })
      vim.keymap.set('n', '<leader>dc', dap.run_to_cursor, { desc = 'DAP run to cursor' })

      vim.keymap.set('n', '<leader>du', function() require('dap-view').toggle() end, { desc = 'DAP toggle UI' })
      vim.keymap.set({ 'n', 'x' }, '<leader>de', function() require('dap-view').hover() end, { desc = 'DAP evaluate expression' })
    end,
  },
}
