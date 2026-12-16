-- Run headless from the checkout with mini.nvim on runtimepath (see README).
local files = require 'mini.files'
local api = vim.api
local root = vim.fn.tempname()
local a, b = root .. '/a', root .. '/b'

---Run Git only in the disposable fixture, without relying on user identity.
---@param cwd string
---@param ... string
local function git(cwd, ...)
  local cmd = { 'git', '-c', 'user.name=test', '-c', 'user.email=test@example.com', '-c', 'commit.gpgsign=false', ... }
  local result = vim.system(cmd, { cwd = cwd, text = true }):wait(5000)
  assert(result.code == 0, result.stderr)
end

---Return the row for an existing filesystem entry, skipping unsynced lines.
---@param name string
local function row(name)
  for i = 1, api.nvim_buf_line_count(0) do
    local entry = files.get_fs_entry(0, i)
    if entry and entry.name == name then return i end
  end
end

---Return the Git sign at a named entry, or nil if it has no sign.
---@param name string
local function sign(name)
  local line = row(name)
  if not line then return end
  local ns = api.nvim_get_namespaces().mini_files_git
  for _, mark in ipairs(api.nvim_buf_get_extmarks(0, ns, 0, -1, { details = true })) do
    if mark[2] == line - 1 and mark[4].sign_text then return vim.trim(mark[4].sign_text) end
  end
end

---@param label string
---@param condition fun(): boolean
local function expect(label, condition)
  assert(vim.wait(3000, condition, 20), 'Timed out: ' .. label)
  print('PASS ' .. label)
end

---@param name string
local function sibling(name)
  files.go_out()
  api.nvim_win_set_cursor(0, { assert(row(name)), 0 })
  files.go_in()
end

local function run()
  vim.o.columns, vim.o.lines = 140, 40
  files.setup()
  require('util.mini_files_git').setup(files)
  for _, dir in ipairs { a, b } do
    vim.fn.mkdir(dir, 'p')
    git(dir, 'init', '-q')
    vim.fn.writefile({ 'base' }, dir .. '/tracked.txt')
    vim.fn.writefile({ 'ignored' }, dir .. '/.gitignore')
    git(dir, 'add', '-A')
    git(dir, 'commit', '-qm', 'init')
    vim.fn.writefile({ 'changed' }, dir .. '/tracked.txt')
  end
  vim.fn.writefile({}, a .. '/ignored')
  files.open(a)
  expect('initial overlay', function() return sign 'tracked.txt' == '~' end)
  sibling 'b'
  expect('sibling overlay', function() return sign 'tracked.txt' == '~' end)
  sibling 'a'
  vim.wait(200) -- Let the navigation events settle before testing the watcher.
  vim.fn.writefile({}, a .. '/external.txt')
  expect('external create after cached A/B/A navigation', function() return sign 'external.txt' == '?' end)
  vim.cmd 'silent undo'
  assert(row 'external.txt' and vim.uv.fs_stat(a .. '/external.txt'), 'undo restored a stale listing')
  print 'PASS refresh undo boundary'

  api.nvim_buf_set_lines(0, 0, 0, false, { 'pending.txt' })
  vim.fn.writefile({ 'base' }, a .. '/tracked.txt')
  vim.fn.writefile({}, a .. '/deferred.txt')
  expect('signs below unsynced line', function()
    return not sign 'tracked.txt' and sign 'external.txt' == '?'
  end)
  assert(vim.fn.getline(1) == 'pending.txt' and not row 'deferred.txt', 'pending edit overwritten')
  vim.cmd 'silent undo'
  expect('deferred refresh after undo', function() return sign 'deferred.txt' == '?' end)

  assert(row '.gitignore' and row 'ignored')
  for _, key in ipairs { 'g.', 'gI', 'R' } do
    vim.fn.maparg(key, 'n', false, true).callback()
  end
  assert(not row '.gitignore' and not row 'ignored' and row 'tracked.txt', 'visibility filters lost on refresh')
  print 'PASS visibility toggles and manual refresh'
end

local ok, err = xpcall(run, debug.traceback)
if ok then files.close() end
vim.fn.delete(root, 'rf')
if not ok then error(err, 0) end
