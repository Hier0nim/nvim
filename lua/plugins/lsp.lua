local ts_root
local compilers = {}

---Use the same workspace and compiler for detection and startup. A local
---TypeScript 6 installation takes precedence over a global TypeScript 7.
---@param name string
local function configure_typescript(name)
  ts_root = ts_root or vim.lsp.config.ts_ls.root_dir
  vim.lsp.config(name, {
    root_dir = function(bufnr, on_dir)
      ts_root(bufnr, function(root)
        if compilers[root] == nil then
          local bin = root .. '/node_modules/.bin/tsc'
          if vim.fn.executable(bin) == 0 then bin = vim.fn.exepath 'tsc' end
          local output = bin ~= '' and vim.system({ bin, '--version' }, { text = true }):wait(3000)
          local version = output and vim.version.parse(output.stdout or '')
          compilers[root] = version and version.major >= 7 and bin or false
        end
        if name == (compilers[root] and 'tsc' or 'ts_ls') then on_dir(root) end
      end)
    end,
    cmd = name == 'tsc' and function(dispatchers, config)
      return vim.lsp.rpc.start({ compilers[config.root_dir], '--lsp', '--stdio' }, dispatchers)
    end or nil,
  })
end

return {
  {
    'nvim-lspconfig',
    auto_enable = true,
    ---Enable an LSP server with its configuration.
    ---@param plugin table
    lsp = function(plugin)
      vim.lsp.config(plugin.name, plugin.lsp or {})
      vim.lsp.enable(plugin.name)
    end,
  },
  {
    'SchemaStore.nvim',
    auto_enable = true,
    after = function()
      local schemastore = require 'schemastore'

      vim.lsp.config('jsonls', {
        settings = {
          json = {
            schemas = schemastore.json.schemas(),
          },
        },
      })
      vim.lsp.config('yamlls', {
        settings = {
          yaml = {
            schemaStore = {
              enable = false,
              url = '',
            },
            schemas = schemastore.yaml.schemas(),
          },
        },
      })
    end,
  },
  {
    'plenary.nvim',
    auto_enable = true,
    dep_of = { 'easy-dotnet.nvim', 'neotest' },
  },
  {
    'tiny-code-action.nvim',
    auto_enable = true,
    event = 'LspAttach',
    keys = {
      { 'gra', mode = { 'n', 'x' }, desc = 'Code action' },
    },
    ---Configure tiny-code-action.nvim with the existing Snacks picker.
    after = function()
      local tiny_code_action = require 'tiny-code-action'
      tiny_code_action.setup {
        backend = 'vim',
        picker = 'snacks',
      }

      vim.keymap.set({ 'n', 'x' }, 'gra', tiny_code_action.code_action, { desc = 'Code action' })
    end,
  },
  {
    'tiny-inline-diagnostic.nvim',
    auto_enable = true,
    lazy = false,
    priority = 900,
    ---Replace built-in virtual text with unobtrusive inline diagnostics.
    after = function()
      require('tiny-inline-diagnostic').setup {
        preset = 'minimal',
        options = {
          use_icons_from_diagnostic = true,
        },
      }
    end,
  },
  {
    'mason.nvim',
    enabled = not nixInfo.isNix,
    priority = 100,
    lazy = false,
    ---Configure mason.nvim and mason-lspconfig.nvim.
    ---@param name string
    load = function(name)
      vim.cmd.packadd(name)
      vim.cmd.packadd 'mason-lspconfig.nvim'

      require('mason').setup()

      require('mason-lspconfig').setup {
        automatic_enable = false,
      }
      vim.cmd.packadd 'mason-tool-installer.nvim'
      require('mason-tool-installer').setup {
        ensure_installed = {
          'lua-language-server',
          'typescript-language-server',
          'html-lsp',
          'css-lsp',
          'json-lsp',
          'yaml-language-server',
          'eslint-lsp',
          'ty',
          'ruff',
          'bash-language-server',
          'stylua',
          'prettierd',
          'shfmt',
          'shellcheck',
          'debugpy',
        },
        run_on_start = false,
        auto_update = false,
        start_delay = 3000,
      }
      vim.api.nvim_create_user_command('MasonUpdateConfigured', function()
        vim.cmd 'MasonToolsUpdate'
      end, { desc = 'Install or update configured Mason tools and LSP servers' })
    end,
  },
  {
    'lazydev.nvim',
    auto_enable = true,
    cmd = { 'LazyDev' },
    ft = 'lua',
    ---Configure lazydev.nvim.
    after = function()
      require('lazydev').setup {
        library = {
          { words = { 'nixInfo%.lze' }, path = nixInfo('lze', 'plugins', 'start', 'lze') .. '/lua' },
          { words = { 'nixInfo%.lze' }, path = nixInfo('lzextras', 'plugins', 'start', 'lzextras') .. '/lua' },
        },
      }
    end,
  },
  {
    'lua_ls',
    for_cat = 'lua',
    lsp = {
      filetypes = { 'lua' },
      settings = {
        Lua = {
          runtime = { version = 'LuaJIT' },
          signatureHelp = { enabled = true },
          diagnostics = {
            globals = { 'nixInfo', 'vim' },
            disable = { 'missing-fields' },
          },
          telemetry = { enabled = false },
        },
      },
    },
  },
  {
    'nixd',
    enabled = nixInfo.isNix,
    for_cat = 'nix',
    lsp = {
      filetypes = { 'nix' },
      settings = {
        nixd = {
          formatting = {
            command = { 'nixfmt' },
          },
          diagnostic = {
            suppress = {
              'sema-escaping-with',
            },
          },
        },
      },
    },
  },
  { 'tsc', for_cat = 'web', lsp = {}, load = configure_typescript },
  { 'ts_ls', for_cat = 'web', lsp = {}, load = configure_typescript },
  { 'html', for_cat = 'web', lsp = {} },
  { 'cssls', for_cat = 'web', lsp = {} },
  { 'jsonls', for_cat = 'web', lsp = { filetypes = { 'json', 'jsonc', 'json5' } } },
  { 'yamlls', for_cat = 'web', lsp = {} },
  { 'eslint', for_cat = 'web', lsp = {} },
  {
    'ty',
    for_cat = 'python',
    lsp = {
      capabilities = { workspace = { didChangeWatchedFiles = { dynamicRegistration = true } } },
      settings = {},
      before_init = function(_, config)
        local python = require('util.python').resolve(config.root_dir)
        config.settings.ty = vim.tbl_deep_extend('keep', config.settings.ty or {}, {
          configuration = { environment = { python = python } },
        })
      end,
    },
  },
  {
    'ruff',
    for_cat = 'python',
    -- ty already reports syntax errors.
    lsp = { init_options = { settings = { showSyntaxErrors = false } } },
  },
  {
    'bashls',
    for_cat = 'shell',
    lsp = {
      filetypes = { 'sh', 'bash' },
    },
  },
}
