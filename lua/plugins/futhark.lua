---Bind Futhark commands even when the language server cannot attach.
---@param args vim.api.keyset.create_autocmd.callback_args
local function setup_buffer(args)
  local buf = args.buf
  local leader = require('util.leader')(buf)

  ---@param keys string
  ---@param command string
  ---@param desc string
  ---@param target? string
  local function map(keys, command, desc, target)
    leader(keys, function()
      local file = vim.api.nvim_buf_get_name(buf)
      local root = vim.fs.root(buf, { 'futhark.pkg', '.git' }) or vim.fs.dirname(file)
      Snacks.terminal({ 'futhark', command, target or file }, { cwd = root, auto_close = command == 'repl' })
    end, desc)
  end

  map('tr', 'test', 'Test file')
  map('ta', 'test', 'Test project', '.')
  map('rb', 'bench', 'Benchmark file')
  map('rr', 'repl', 'Open REPL with file')
end

return {
  {
    'futhark-vim',
    for_cat = 'futhark',
    lazy = false,
    after = function()
      vim.api.nvim_create_autocmd('FileType', { pattern = 'fut', callback = setup_buffer })
    end,
  },
  {
    'futhark_lsp',
    for_cat = 'futhark',
    lsp = {
      on_attach = function(client, bufnr)
        -- Futhark 0.27 advertises a legend but has no semantic token handler.
        local tokens = client.server_capabilities.semanticTokensProvider
        if tokens and not tokens.full and not tokens.range then
          client.server_capabilities.semanticTokensProvider = nil
        end
        vim.lsp.codelens.enable(true, { bufnr = bufnr })
      end,
    },
  },
}
