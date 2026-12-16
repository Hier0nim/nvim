local M = {}

---Find the first executable interpreter in the active or project environment.
---@param root? string Project directory or file. Defaults to the current buffer.
---@return string
function M.resolve(root)
  for _, name in ipairs { 'VIRTUAL_ENV', 'CONDA_PREFIX' } do
    local prefix = vim.env[name]
    if prefix and prefix ~= '' then
      local python = vim.fs.joinpath(prefix, 'bin', 'python')
      if vim.fn.executable(python) == 1 then return python end
    end
  end

  local start = root or vim.api.nvim_buf_get_name(0)
  if start == '' then start = vim.fn.getcwd() end
  if vim.fn.isdirectory(start) == 0 then start = vim.fs.dirname(start) end
  for _, dir in ipairs(vim.fs.find('.venv', { path = start, upward = true, limit = math.huge })) do
    local python = vim.fs.joinpath(dir, 'bin', 'python')
    if vim.fn.executable(python) == 1 then return python end
  end

  local python = vim.fn.exepath 'python3'
  return python ~= '' and python or vim.fn.exepath 'python'
end

return M
