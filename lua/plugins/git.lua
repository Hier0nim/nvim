return {
  {
    'gitsigns.nvim',
    auto_enable = true,
    event = 'DeferredUIEnter',
    ---Configure gitsigns and its keymaps.
    after = function()
      ---Attach gitsigns keymaps to a buffer.
      ---@param bufnr integer
      local function on_attach(bufnr)
        local gs = package.loaded.gitsigns

        ---Create a buffer-local keymap.
        ---@param mode string|string[]
        ---@param lhs string
        ---@param rhs string|function
        ---@param opts table|nil
        local function map(mode, lhs, rhs, opts)
          opts = opts or {}
          opts.buffer = bufnr
          vim.keymap.set(mode, lhs, rhs, opts)
        end

        ---Jump to the next hunk, respecting diff mode.
        ---@return string
        local function next_hunk()
          if vim.wo.diff then
            return ']c'
          end
          vim.schedule(function() gs.nav_hunk 'next' end)
          return '<Ignore>'
        end

        ---Jump to the previous hunk, respecting diff mode.
        ---@return string
        local function prev_hunk()
          if vim.wo.diff then
            return '[c'
          end
          vim.schedule(function() gs.nav_hunk 'prev' end)
          return '<Ignore>'
        end

        ---Stage the hunk selected in visual mode.
        local function stage_visual_hunk()
          gs.stage_hunk { vim.fn.line '.', vim.fn.line 'v' }
        end

        ---Reset the hunk selected in visual mode.
        local function reset_visual_hunk()
          gs.reset_hunk { vim.fn.line '.', vim.fn.line 'v' }
        end

        ---Blame the current line.
        local function blame_line()
          gs.blame_line { full = false }
        end

        ---Diff against the last commit.
        local function diff_last_commit()
          gs.diffthis '~'
        end

        map({ 'n', 'v' }, ']h', next_hunk, { expr = true, desc = 'Jump to next hunk' })
        map({ 'n', 'v' }, '[h', prev_hunk, { expr = true, desc = 'Jump to previous hunk' })

        map('v', '<leader>gs', stage_visual_hunk, { desc = 'Stage git hunk' })
        map('v', '<leader>gr', reset_visual_hunk, { desc = 'Reset git hunk' })

        map('n', '<leader>gs', gs.stage_hunk, { desc = 'Git stage hunk' })
        map('n', '<leader>gr', gs.reset_hunk, { desc = 'Git reset hunk' })
        map('n', '<leader>gS', gs.stage_buffer, { desc = 'Git stage buffer' })
        map('n', '<leader>gu', gs.undo_stage_hunk, { desc = 'Undo stage hunk' })
        map('n', '<leader>gR', gs.reset_buffer, { desc = 'Git reset buffer' })
        map('n', '<leader>gp', gs.preview_hunk, { desc = 'Preview git hunk' })
        map('n', '<leader>gb', blame_line, { desc = 'Git blame line' })
        map('n', '<leader>gd', gs.diffthis, { desc = 'Git diff against index' })
        map('n', '<leader>gD', diff_last_commit, { desc = 'Git diff against last commit' })

        map('n', '<leader>ub', gs.toggle_current_line_blame, { desc = 'Toggle git blame line' })
        map('n', '<leader>uG', gs.toggle_deleted, { desc = 'Toggle deleted lines' })

        map({ 'o', 'x' }, 'ih', ':<C-U>Gitsigns select_hunk<CR>', { desc = 'Select git hunk' })
      end

      require("gitsigns").setup {
        signs = {
          add = { text = '▎' },
          change = { text = '▎' },
          delete = { text = '▎' },
          topdelete = { text = '▔' },
          changedelete = { text = '▎' },
          untracked = { text = '┊' },
        },
        on_attach = on_attach,
      }
    end,
  },
  {
    'codediff.nvim',
    auto_enable = true,
    -- CodeDiff defers loading its native library until the first command.
    lazy = false,
    after = function()
      vim.keymap.set('n', '<leader>gC', '<cmd>CodeDiff<CR>', { desc = 'Review changes in CodeDiff' })
    end,
  },
}
