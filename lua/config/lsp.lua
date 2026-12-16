local M = {}

-- Use libuv for LSP file watching on Linux instead of one inotifywait process per
-- registration. libuv shares one inotify instance and adds a watch per directory.
-- Private API: re-check after Neovim upgrades.
if vim.fn.has 'linux' == 1 then
  require('vim.lsp._watchfiles')._watchfunc = vim._watch.watchdirs
end

vim.diagnostic.config {
  virtual_text = false,
  signs = {
    text = {
      [vim.diagnostic.severity.ERROR] = '',
      [vim.diagnostic.severity.WARN] = '',
      [vim.diagnostic.severity.INFO] = '',
      [vim.diagnostic.severity.HINT] = '󰌵',
    },
  },
}

vim.api.nvim_create_autocmd('LspAttach', {
  group = vim.api.nvim_create_augroup('LspKeymaps', { clear = true }),
  desc = 'Configure buffer-local LSP features',
  callback = function(args)
    local bufnr = args.buf
    local client = vim.lsp.get_client_by_id(args.data.client_id)

    if not client then return end
    if client.name == 'ruff' then
      client.server_capabilities.hoverProvider = false
    end

    ---Set a normal-mode LSP keymap scoped to the buffer.
    ---@param keys string
    ---@param func function
    ---@param desc string|nil
    local function nmap(keys, func, desc)
      if desc then
        desc = 'LSP: ' .. desc
      end
      vim.keymap.set('n', keys, func, { buffer = bufnr, desc = desc })
    end

    local Snacks = require 'snacks'

    nmap('gd', Snacks.picker.lsp_definitions, 'Goto definition')
    nmap('gD', Snacks.picker.lsp_declarations, 'Goto declaration')
    nmap('grr', Snacks.picker.lsp_references, 'Goto references')
    nmap('gri', Snacks.picker.lsp_implementations, 'Goto implementation')
    nmap('grt', Snacks.picker.lsp_type_definitions, 'Goto type definition')

    if client:supports_method('textDocument/linkedEditingRange', bufnr) then
      vim.lsp.linked_editing_range.enable(true, { bufnr = bufnr })
    end

    if vim.bo[bufnr].filetype == 'cs' then return end -- EasyDotnet owns <leader>ci.
    local provider = client.server_capabilities.codeActionProvider
    local kinds = type(provider) == 'table' and provider.codeActionKinds
    if kinds and vim.iter(kinds):any(function(kind) return vim.startswith(kind, 'source.organizeImports') end) then
      nmap('<leader>ci', function()
        vim.lsp.buf.code_action { context = { only = { 'source.organizeImports' } }, apply = true }
      end, 'Organize imports')
    end
  end,
})

return M
