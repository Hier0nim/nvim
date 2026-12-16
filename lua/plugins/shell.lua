---Run the saved script using its shebang or Neovim's detected dialect.
local function run_script()
  local file = vim.api.nvim_buf_get_name(0)
  local cmd = { file }
  if vim.fn.executable(file) == 0 or not vim.fn.getline(1):match '^#!' then
    local shell = vim.b.is_bash == 1 and 'bash' or vim.b.is_kornshell == 1 and 'ksh' or vim.bo.filetype
    table.insert(cmd, 1, shell)
  end
  Snacks.terminal(cmd, { auto_close = false })
end

if nixInfo.has_category 'shell' then
  vim.api.nvim_create_autocmd('FileType', {
    pattern = { 'sh', 'bash', 'zsh' },
    callback = function(args)
      vim.keymap.set('n', '<leader>rr', run_script, { buffer = args.buf, desc = 'Run current file' })
    end,
  })
end

return {
  {
    'nvim-lint',
    auto_enable = true,
    ft = 'zsh',
    after = function()
      -- bashls already runs ShellCheck for sh and bash.
      vim.api.nvim_create_autocmd('BufWritePost', {
        desc = 'Check Zsh syntax',
        callback = function(args)
          if vim.bo[args.buf].filetype == 'zsh' then require('lint').try_lint 'zsh' end
        end,
      })
    end,
  },
}
