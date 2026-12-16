local python = nixInfo.has_category 'python'
local web = nixInfo.has_category 'web'

---Defer discovery and adapter setup until the first test command.
local function test()
  nixInfo.lze.trigger_load 'neotest'
  return require 'neotest'
end

---Bind tests for Python and workspaces with a local Vitest installation.
---@param args vim.api.keyset.create_autocmd.callback_args
local function setup_buffer(args)
  local is_python = args.match == 'python'
  if is_python then
    if not python then return end
  elseif not web or not vim.fs.root(args.buf, 'node_modules/.bin/vitest') then
    return
  end

  local map = require('util.leader')(args.buf)
  map('tr', function() test().run.run() end, 'Run nearest test')
  map('ta', function() test().run.run(vim.fn.expand '%:p') end, 'Test file')
  map('tl', function() test().run.run_last() end, 'Repeat last test')
  map('tf', function() test().jump.next { status = 'failed' } end, 'Next failed test')
  map('tt', function() test().summary.toggle() end, 'Toggle test summary')
  map('to', function() test().output.open { enter = true } end, 'Show test output')
  map('ts', function() test().run.stop() end, 'Stop test')
  if is_python and nixInfo.has_category 'debug' then
    map('td', function()
      nixInfo.lze.trigger_load 'nvim-dap'
      test().run.run { strategy = 'dap' }
    end, 'Debug nearest test')
  end
end

if nixInfo.has_category 'testing' then
  vim.api.nvim_create_autocmd('FileType', {
    pattern = { 'python', 'javascript', 'javascriptreact', 'typescript', 'typescriptreact' },
    callback = setup_buffer,
  })
end

return {
  { 'nvim-nio', auto_enable = true, dep_of = { 'neotest' } },
  { 'neotest-python', auto_enable = true, dep_of = { 'neotest' } },
  { 'neotest-vitest', auto_enable = true, dep_of = { 'neotest' } },
  {
    'neotest',
    auto_enable = true,
    lazy = true,
    after = function()
      local adapters = {}
      if python then
        adapters[#adapters + 1] = require 'neotest-python' {
          dap = { justMyCode = false },
          python = require('util.python').resolve,
          runner = 'pytest',
        }
      end
      if web then adapters[#adapters + 1] = require 'neotest-vitest' end
      require('neotest').setup { adapters = adapters }
    end,
  },
}
