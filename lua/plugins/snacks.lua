local project_session = require 'util.project_session'

return {
  {
    'snacks.nvim',
    auto_enable = true,
    lazy = false,
    priority = 1000,
    ---Configure Snacks and related keymaps.
    after = function()
      require('util.lazygit').setup(nixInfo)

      require('snacks').setup {
        bigfile = {
          setup = function(ctx)
            vim.b[ctx.buf].completion = false
            vim.b[ctx.buf].minihipatterns_disable = true
            Snacks.util.wo(0, { wrap = false, linebreak = false, list = false,
              relativenumber = false, spell = false, foldmethod = 'manual', statuscolumn = '' })
          end,
        },
        dashboard = {
          preset = {
            keys = {
              { icon = ' ', key = 'f', desc = 'Find files', action = '<leader>ff' },
              { icon = ' ', key = 'n', desc = 'New file', action = ':enew' },
              { icon = ' ', key = 'q', desc = 'Quit', action = ':qall' },
            },
          },
          sections = {
            { section = 'header' },
            { section = 'keys', gap = 1, padding = 1 },
            { icon = ' ', title = 'Recent Git repositories', section = 'projects', limit = 5,
              session = false, pick = false, action = project_session.select_project, indent = 2, padding = 1 },
            function()
              local cwd = vim.fn.getcwd()
              return { icon = ' ', title = 'Recent files (repository)', section = 'recent_files',
                cwd = Snacks.git.get_root(cwd) or cwd, limit = 10, indent = 2, padding = 1 }
            end,
            { icon = ' ', title = 'Recent files (global)', section = 'recent_files', limit = 10,
              indent = 2, padding = 1 },
          },
        },
        profiler = {},
        quickfile = {},
        words = {},
        gitbrowse = {},
        rename = {},
        dim = {},
        zen = {},
        picker = {},
        git = {},
        terminal = {},
        scope = {},
        toggle = {},
        input = {},
        indent = {},
        statuscolumn = {
          left = { 'mark', 'git' },
          right = { 'sign', 'fold' },
          folds = {
            open = false,
            git_hl = false,
          },
          git = {
            patterns = { 'GitSign' },
          },
          refresh = 50,
        },
        lazygit = {
          config = {
            gui = {
              -- Initial lazygit screen mode: 'normal', 'half' or 'full'.
              screenMode = 'half',
            },
            os = {
              editPreset = 'nvim-remote',
              edit = vim.v.progpath
                .. [=[ --server "$NVIM" --remote-send '<cmd>lua nixInfo.lazygit_fix({{filename}})<CR>']=],
              editAtLine = vim.v.progpath
                .. [=[ --server "$NVIM" --remote-send '<cmd>lua nixInfo.lazygit_fix({{filename}}, {{line}})<CR>']=],
              openDirInEditor = vim.v.progpath
                .. [=[ --server "$NVIM" --remote-send '<cmd>lua nixInfo.lazygit_fix({{dir}})<CR>']=],
              editAtLineAndWait = nixInfo(vim.v.progpath, 'progpath') .. ' +{{line}} {{filename}}',
            },
          },
        },
      }

      -- Find
      vim.keymap.set('n', '<leader>ff', Snacks.picker.smart, { desc = 'Find files' })
      vim.keymap.set('n', '<leader>fg', Snacks.picker.grep, { desc = 'Grep' })
      vim.keymap.set({ 'n', 'x' }, '<leader>fw', Snacks.picker.grep_word, { desc = 'Grep word/selection' })
      vim.keymap.set('n', '<leader>fr', Snacks.picker.recent, { desc = 'Recent files' })
      vim.keymap.set('n', '<leader>fb', Snacks.picker.buffers, { desc = 'Buffers' })
      vim.keymap.set('n', '<leader>fs', Snacks.picker.lsp_symbols, { desc = 'Document symbols' })
      vim.keymap.set('n', '<leader>fS', Snacks.picker.lsp_workspace_symbols, { desc = 'Workspace symbols' })
      vim.keymap.set('n', '<leader>fd', Snacks.picker.diagnostics, { desc = 'Diagnostics' })
      vim.keymap.set('n', '<leader>fD', Snacks.picker.diagnostics_buffer, { desc = 'Buffer diagnostics' })
      vim.keymap.set('n', '<leader>fj', Snacks.picker.jumps, { desc = 'Jumps' })
      vim.keymap.set('n', '<leader>fm', Snacks.picker.marks, { desc = 'Marks' })
      vim.keymap.set('n', '<leader>fk', Snacks.picker.keymaps, { desc = 'Keymaps' })
      vim.keymap.set('n', '<leader>fh', Snacks.picker.help, { desc = 'Help pages' })
      vim.keymap.set('n', '<leader>fu', Snacks.picker.undo, { desc = 'Undo history' })
      vim.keymap.set('n', '<leader>fR', Snacks.picker.resume, { desc = 'Resume picker' })
      vim.keymap.set('n', '<leader>fG', Snacks.picker.git_files, { desc = 'Git files' })
      vim.keymap.set('n', '<leader>fl', Snacks.picker.lines, { desc = 'Buffer lines' })
      vim.keymap.set('n', '<leader>fB', Snacks.picker.grep_buffers, { desc = 'Grep open buffers' })
      vim.keymap.set('n', '<leader>fq', Snacks.picker.qflist, { desc = 'Quickfix list' })
      vim.keymap.set('n', '<leader>fp', Snacks.picker.projects, { desc = 'Projects' })
      vim.keymap.set('n', '<leader>fc', Snacks.picker.commands, { desc = 'Commands' })
      vim.keymap.set('n', '<leader>fC', Snacks.picker.command_history, { desc = 'Command history' })
      vim.keymap.set('n', '<leader>f/', Snacks.picker.search_history, { desc = 'Search history' })

      -- Git
      vim.keymap.set('n', '<leader>gg', Snacks.lazygit.open, { desc = 'LazyGit' })
      vim.keymap.set({ 'n', 'v' }, '<leader>gB', Snacks.gitbrowse.open, { desc = 'Git browse' })
      vim.keymap.set('n', '<leader>gl', Snacks.picker.git_log, { desc = 'Git log' })
      vim.keymap.set('n', '<leader>gf', Snacks.picker.git_log_file, { desc = 'Git file history' })

      -- Terminal
      vim.keymap.set('n', '<C-\\>', Snacks.terminal.open, { desc = 'Terminal' })

      -- References
      vim.keymap.set('n', ']r', function() Snacks.words.jump(vim.v.count1) end, { desc = 'Next reference' })
      vim.keymap.set('n', '[r', function() Snacks.words.jump(-vim.v.count1) end, { desc = 'Prev reference' })

      -- Code
      vim.keymap.set('n', '<leader>cR', Snacks.rename.rename_file, { desc = 'Rename file' })

      vim.keymap.set('n', '<leader>up', function() Snacks.profiler.toggle() end, { desc = 'Profiler (experimental)' })

      -- UI toggles
      vim.keymap.set('n', '<leader>uz', function() Snacks.zen() end, { desc = 'Zen mode' })
      vim.keymap.set('n', '<leader>uZ', function() Snacks.zen.zoom() end, { desc = 'Zen zoom' })

      Snacks.toggle.option('spell', { name = 'Spelling' }):map '<leader>us'
      Snacks.toggle.option('wrap', { name = 'Wrap' }):map '<leader>uw'
      Snacks.toggle.option('relativenumber', { name = 'Relative number' }):map '<leader>uL'
      Snacks.toggle.diagnostics():map '<leader>ud'
      Snacks.toggle.line_number():map '<leader>ul'
      Snacks.toggle.treesitter():map '<leader>uT'
      Snacks.toggle.inlay_hints():map '<leader>uh'
      Snacks.toggle.dim():map '<leader>uD'
    end,
  },
}
