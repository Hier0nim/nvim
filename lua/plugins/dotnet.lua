-- Project files share the XML filetype with unrelated documents.
if nixInfo.has_category 'dotnet' then
  vim.api.nvim_create_autocmd({ 'BufReadPre', 'BufNewFile' }, {
    pattern = { '*.cs', '*.csproj', '*.fsproj', '*.sln', '*.slnx', '*.props' },
    callback = function(args)
      nixInfo.lze.trigger_load 'easy-dotnet.nvim'
      local dotnet = require 'easy-dotnet'
      local map = require('util.leader')(args.buf)
      map('rr', dotnet.run_profile_default, 'Run default project')
      if nixInfo.has_category 'debug' then map('rd', dotnet.debug_profile_default, 'Debug default project') end
      map('rb', dotnet.build_default_quickfix, 'Build default project')
      map('rB', dotnet.build_solution, 'Build solution')
      map('rw', dotnet.watch_default, 'Watch default project')
      map('rs', '<cmd>Dotnet stop<CR>', 'Stop running job')
      map('rm', '<cmd>Dotnet<CR>', 'Dotnet action menu')
      map('tt', '<cmd>Dotnet testrunner<CR>', 'Toggle test runner')
      if vim.fs.ext(args.file) == 'cs' then
        map('ci', '<cmd>Dotnet lsp fixusings<CR>', 'Remove unnecessary usings')
      end
    end,
  })
end

return {
  {
    'easy-dotnet.nvim',
    auto_enable = true,
    cmd = { 'Dotnet' },
    ---Configure easy-dotnet.nvim.
    after = function()
      if nixInfo.has_category 'debug' then nixInfo.lze.trigger_load 'nvim-dap' end

      require('easy-dotnet').setup {
        picker = 'snacks',
        lsp = {
          enabled = true,
          set_fold_expr = false,
          preload_roslyn = true,
          roslynator_enabled = true,
          easy_dotnet_analyzer_enabled = true,
          auto_refresh_codelens = true,
          restart_roslyn_on_branch_change = true,
        },
        debugger = {
          auto_register_dap = nixInfo.has_category 'debug',
          console = 'integratedTerminal',
          apply_value_converters = true,
          bin_path = nil,
          engine = 'netcoredbg',
          mem_cpu_usage = false,
        },
        test_runner = {
          auto_start_testrunner = true,
          viewmode = 'float',
          mappings = {
            -- Buffer integration (source files)
            run_test_from_buffer = { lhs = '<leader>tr', desc = 'Run test from buffer' },
            run_all_tests_from_buffer = { lhs = '<leader>ta', desc = 'Run all tests in file' },
            get_build_errors = { lhs = '<leader>te', desc = 'Get build errors' },
            peek_stack_trace_from_buffer = { lhs = '<leader>tp', desc = 'Peek stack trace' },
            debug_test_from_buffer = { lhs = '<leader>td', desc = 'Debug test from buffer' },
            -- Test runner window
            debug_test = { lhs = 'd', desc = 'Debug test' },
            go_to_file = { lhs = 'g', desc = 'Go to file' },
            run_all = { lhs = 'R', desc = 'Run all tests' },
            run = { lhs = 'r', desc = 'Run test' },
            peek_stacktrace = { lhs = 'p', desc = 'Peek stacktrace' },
            expand = { lhs = 'o', desc = 'Expand' },
            expand_node = { lhs = 'E', desc = 'Expand node' },
            collapse_all = { lhs = 'W', desc = 'Collapse all' },
            close = { lhs = 'q', desc = 'Close test runner' },
            refresh_testrunner = { lhs = '<C-r>', desc = 'Refresh' },
            cancel = { lhs = '<C-c>', desc = 'Cancel' },
            next_failure = { lhs = ']f', desc = 'Next failing test' },
            prev_failure = { lhs = '[f', desc = 'Previous failing test' },
          },
        },
        projx_lsp = { enabled = true },
        csproj_mappings = true,
        fsproj_mappings = false,
        notifications = { handler = false },
        auto_bootstrap_namespace = {
          type = 'file_scoped',
          enabled = true,
          use_clipboard_json = { behavior = 'never', register = '+' },
        },
      }
    end,
  },
}
