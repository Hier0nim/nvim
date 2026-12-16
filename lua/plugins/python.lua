local python = require 'util.python'

if nixInfo.has_category 'python' then
  vim.api.nvim_create_autocmd('FileType', {
    pattern = 'python',
    callback = function(args)
      local map = require('util.leader')(args.buf)
      local terminal
      local function stop()
        if terminal and terminal:buf_valid() then terminal:close() end
      end
      map('rr', function()
        stop()
        terminal = Snacks.terminal.open({ python.resolve(), vim.api.nvim_buf_get_name(0) }, { auto_close = false })
      end, 'Run or restart current file')
      map('rs', stop, 'Stop current file')
      if nixInfo.has_category 'debug' then
        map('rd', function()
          nixInfo.lze.trigger_load 'nvim-dap'
          require('dap').continue()
        end, 'Debug current file')
      end
      map('re', function() vim.notify(python.resolve()) end, 'Show Python interpreter')
    end,
  })
end

return {
  {
    'nvim-dap-python',
    auto_enable = true,
    on_plugin = { 'nvim-dap' },
    after = function()
      local dap_python = require 'dap-python'
      dap_python.resolve_python = python.resolve
      dap_python.setup('debugpy-adapter', { pythonPath = python.resolve })
    end,
  },
}
