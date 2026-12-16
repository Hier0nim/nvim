---Create a normal-mode leader mapping helper for one buffer.
---@param bufnr integer
---@return fun(keys: string, action: string|function, desc: string)
return function(bufnr)
  return function(keys, action, desc)
    vim.keymap.set('n', '<leader>' .. keys, action, { buffer = bufnr, desc = desc })
  end
end
