local M = {}
local did_setup = false

---Attach live filesystem refreshes and Git status overlays to mini.files.
---@param MiniFiles table
function M.setup(MiniFiles)
  if did_setup then
    return
  end
  did_setup = true

  local api, uv = vim.api, vim.uv
  local ns = api.nvim_create_namespace 'mini_files_git'
  local group = api.nvim_create_augroup('MiniFilesGit', { clear = true })
  local explorers, views, windows = {}, {}, {}
  local directories, repos = {}, {}
  local timer, sorted_path
  local interval = 30000
  local has_git = vim.fn.executable 'git' == 1
  local reconcile_queued, updating = false, false

  local function close(handle)
    handle:stop()
    handle:close()
  end

  local function parent(path)
    local dir = path:match '^(.*)/[^/]+$'
    return dir == '' and '/' or dir
  end

  local function relative(path, root)
    return path:sub(#root + (root == '/' and 1 or 2))
  end

  local function cached_repo(dir)
    while dir do
      if repos[dir] then
        return repos[dir]
      end
      dir = parent(dir)
    end
  end

  local function ignored_ancestor(status, dir)
    while dir do
      if status[dir] == '!!' then
        return '!!'
      end
      dir = parent(dir)
    end
  end

  local function entry_status(entry)
    local repo = cached_repo(parent(entry.path))
    if repo and repo.status then
      local path = relative(entry.path, repo.root)
      return repo.status[path] or ignored_ancestor(repo.status, parent(path))
    end
  end

  ---Use a theme-derived shade between dotfiles (Comment) and ignored entries (NonText).
  local function set_untracked_highlight()
    local dot = vim.api.nvim_get_hl(0, { name = 'Comment', link = false }).fg
    local ignored = vim.api.nvim_get_hl(0, { name = 'NonText', link = false }).fg
    if not dot or not ignored then
      vim.api.nvim_set_hl(0, 'MiniFilesUntracked', { link = 'Comment' })
      return
    end
    local fg = 0
    for _, shift in ipairs { 0, 8, 16 } do
      local scale = 2 ^ shift
      local channel = math.floor((math.floor(dot / scale) % 256 + math.floor(ignored / scale) % 256) / 2)
      fg = fg + channel * scale
    end
    vim.api.nvim_set_hl(0, 'MiniFilesUntracked', { fg = fg })
  end
  set_untracked_highlight()
  vim.api.nvim_create_autocmd('ColorScheme', { group = group, callback = set_untracked_highlight })

  MiniFiles.config.content.highlight = function(entry)
    local status = entry_status(entry)
    if status == '!!' then
      return 'NonText'
    end
    if vim.startswith(entry.name, '.') then
      return 'Comment'
    end
    return status == '??' and 'MiniFilesUntracked' or MiniFiles.default_highlight(entry)
  end
  MiniFiles.config.content.sort = function(entries)
    -- MiniFiles skips sorting when it redisplays a cached directory.
    sorted_path = entries[1] and parent(entries[1].path)
    local dots, normal, ignored = {}, {}, {}
    for _, entry in ipairs(entries) do
      local bucket = entry_status(entry) == '!!' and ignored or (vim.startswith(entry.name, '.') and dots or normal)
      bucket[#bucket + 1] = entry
    end
    local sorted = vim.list_extend(MiniFiles.default_sort(dots), MiniFiles.default_sort(normal))
    return vim.list_extend(sorted, MiniFiles.default_sort(ignored))
  end

  local function read_relative(dir, filename, pattern)
    local ok, lines = pcall(vim.fn.readfile, dir .. '/' .. filename, '', 1)
    local path = ok and lines[1]
    if path and pattern then
      path = path:match(pattern)
    end
    if not path or path == '' then
      return
    end
    return vim.fs.normalize(vim.startswith(path, '/') and path or dir .. '/' .. path)
  end

  local symbols = {
    [' M'] = { '~', 'MiniDiffSignChange' },
    ['M '] = { '≈', 'MiniDiffSignChange' },
    ['MM'] = { '≋', 'MiniDiffSignChange' },
    ['A '] = { '+', 'MiniDiffSignAdd' },
    ['AA'] = { '✚', 'MiniDiffSignAdd' },
    ['D '] = { '−', 'MiniDiffSignDelete' },
    ['AM'] = { '⊕', 'MiniDiffSignChange' },
    ['AD'] = { '⊖', 'MiniDiffSignChange' },
    ['R '] = { '➜', 'MiniDiffSignChange' },
    ['U '] = { '‼', 'MiniDiffSignChange' },
    ['UU'] = { '⇆', 'MiniDiffSignAdd' },
    ['UA'] = { '⊗', 'MiniDiffSignAdd' },
    ['??'] = { '?', 'MiniDiffSignDelete' },
  }

  local function sign_for(status, path)
    local result = symbols[status]
    if not result then
      local index, worktree = status:sub(1, 1), status:sub(2, 2)
      if index == 'U' or worktree == 'U' then
        result = symbols['U ']
      elseif index == 'R' or index == 'C' then
        result = symbols['R ']
      elseif index == 'D' or worktree == 'D' then
        result = symbols['D ']
      elseif index == 'A' then
        result = symbols['A ']
      else
        result = symbols[' M']
      end
    end
    if (uv.fs_lstat(path) or {}).type == 'link' then
      return '@' .. result[1], 'MiniDiffSignDelete'
    end
    return unpack(result)
  end

  ---Parse NUL-delimited porcelain v1, whose paths are unquoted and may contain newlines.
  ---For rename/copy records, Git emits the destination followed by the source path.
  ---@param content string
  ---@return table<string, string>
  local function parse_git_status(content)
    ---@type table<string, string>
    local status_map = {}
    local offset = 1

    while offset <= #content do
      local record_end = content:find('\0', offset, true)
      if not record_end then
        break
      end
      local record = content:sub(offset, record_end - 1)
      offset = record_end + 1

      local status = record:sub(1, 2)
      local file_path = record:sub(4):gsub('/$', '')
      if status:find '[RC]' then
        local source_end = content:find('\0', offset, true)
        if not source_end then
          break
        end
        offset = source_end + 1
      end

      if #status == 2 and file_path ~= '' then
        status_map[file_path] = status
        -- An ignored child does not make its parent ignored.
        if status ~= '!!' then
          local dir = parent(file_path)
          while dir do
            status_map[dir] = status_map[dir] or status
            dir = parent(dir)
          end
        end
      end
    end

    return status_map
  end

  local function children_by_dir(status)
    local dirs = {}
    for path, code in pairs(status) do
      local dir, name = path:match '^(.*)/([^/]+)$'
      dir, name = dir or '', name or path
      dirs[dir] = dirs[dir] or {}
      dirs[dir][name] = code
    end
    return dirs
  end

  local empty = {}

  local function stamp(path)
    local stat = uv.fs_stat(path)
    if not stat then
      return false
    end
    local m, c = stat.mtime, stat.ctime
    return ('%s:%s:%s:%s:%s:%s:%s'):format(stat.type, stat.ino, stat.size, m.sec, m.nsec, c.sec, c.nsec)
  end

  local function is_clean(view)
    if not api.nvim_buf_is_loaded(view.buf) then
      return true
    end
    local tick = api.nvim_buf_get_changedtick(view.buf)
    if view.clean_tick == tick then
      return true
    end
    if not vim.deep_equal(view.lines, api.nvim_buf_get_lines(view.buf, 0, -1, false)) then
      return false
    end
    view.clean_tick = tick
    return true
  end

  local function repo_dir(view, repo)
    return view.path == repo.root and '' or relative(view.path, repo.root)
  end

  local function paint(view)
    local repo = view.repo
    if not view.directory or not repo or not repo.status then
      return
    end
    local tick = api.nvim_buf_get_changedtick(view.buf)
    local children = repo.children[repo_dir(view, repo)] or empty
    if tick == view.paint_tick and vim.deep_equal(children, view.painted_children) then
      return
    end

    local candidates, marks = {}, {}
    for name, status in pairs(children) do
      if status ~= '!!' then
        candidates[(name:gsub('\n', '<NL>'))] = true
      end
    end
    if next(candidates) then
      local prefix = repo.root == '/' and '/' or repo.root .. '/'
      local clean = is_clean(view)
      local lines = clean and view.lines or api.nvim_buf_get_lines(view.buf, 0, -1, false)
      for row, line in ipairs(lines) do
        local col = line:match '^/%d+/.-/()'
        if col and (not clean or candidates[line:sub(col)]) then
          local entry = MiniFiles.get_fs_entry(view.buf, row)
          local status = entry and entry.path and vim.startswith(entry.path, prefix) and repo.status[relative(entry.path, repo.root)]
          if status and status ~= '!!' then
            local sign, hl = sign_for(status, entry.path)
            local name_hl = not vim.startswith(entry.name, '.') and status ~= '??' and line:sub(col) == entry.name:gsub('\n', '<NL>')
            marks[#marks + 1] = { row - 1, col - 1, #line, sign, hl, name_hl }
          end
        end
      end
    end
    if tick ~= view.paint_tick or not vim.deep_equal(view.marks, marks) then
      if view.marks and #view.marks > 0 then
        api.nvim_buf_clear_namespace(view.buf, ns, 0, -1)
      end
      for _, mark in ipairs(marks) do
        local row, col, end_col, sign, hl, name_hl = unpack(mark)
        api.nvim_buf_set_extmark(view.buf, ns, row, 0, { sign_text = sign, sign_hl_group = hl, priority = 2 })
        if name_hl then
          api.nvim_buf_set_extmark(view.buf, ns, row, col, { end_col = end_col, hl_group = hl, priority = 103 })
        end
      end
    end
    view.paint_tick, view.painted_children, view.marks = tick, children, marks
  end

  local function class(status, name)
    if status == '!!' then
      return '!!'
    end
    if status == '??' and not vim.startswith(name, '.') then
      return '??'
    end
  end

  local function classification(view, repo)
    if not repo or not repo.status then
      return empty
    end
    local dir = repo_dir(view, repo)
    return repo.children[dir] or empty, ignored_ancestor(repo.status, dir)
  end

  local function classification_changed(view)
    if not view.directory then
      return false
    end
    local current, inherited = classification(view, view.repo)
    local previous, old_inherited = view.classified or empty, view.inherited
    if inherited == old_inherited and vim.deep_equal(current, previous) then
      return false
    end
    local function differs(name)
      return (not view.explorer.hide_dots or not vim.startswith(name, '.'))
        and class(previous[name] or old_inherited, name) ~= class(current[name] or inherited, name)
        and uv.fs_lstat(view.path .. '/' .. name) ~= nil
    end
    if inherited ~= old_inherited then
      local scan = uv.fs_scandir(view.path)
      local name = scan and uv.fs_scandir_next(scan)
      while name do
        if differs(name) then
          return true
        end
        name = uv.fs_scandir_next(scan)
      end
    else
      for name in pairs(current) do
        if differs(name) then
          return true
        end
      end
      for name in pairs(previous) do
        if not current[name] and differs(name) then
          return true
        end
      end
    end
    view.classified, view.inherited = current, inherited
    return false
  end

  local function filter(explorer)
    return function(entry)
      return (not explorer.hide_dots or not vim.startswith(entry.name, '.'))
        and (not explorer.hide_ignored or entry_status(entry) ~= '!!')
        and (MiniFiles.config.content.filter or MiniFiles.default_filter)(entry)
    end
  end

  local function refresh(explorer, toggle)
    for _, view in pairs(explorer.views) do
      if view.directory and not is_clean(view) then
        return false
      end
    end
    if toggle then
      explorer[toggle] = not explorer[toggle]
    end

    -- A content option forces a reread without applying edits. MiniFiles
    -- preserves cursors by name, but only disables undo for new buffers.
    local undo = {}
    updating = true
    local ok, err = xpcall(function()
      for buf, view in pairs(explorer.views) do
        if view.directory and api.nvim_buf_is_loaded(buf) then
          local opts = { buf = buf, scope = 'local' }
          undo[buf] = api.nvim_get_option_value('undolevels', opts)
          api.nvim_set_option_value('undolevels', -1, opts)
        end
      end
      local content = toggle and { filter = filter(explorer) } or { sort = MiniFiles.config.content.sort }
      MiniFiles.refresh { content = content }
    end, debug.traceback)
    local restore_error
    for buf, levels in pairs(undo) do
      if api.nvim_buf_is_valid(buf) then
        local restored, message = pcall(api.nvim_set_option_value, 'undolevels', levels, { buf = buf, scope = 'local' })
        if not restored then
          restore_error = restore_error or message
        end
      end
    end
    updating = false
    if not ok or restore_error then
      if toggle then
        explorer[toggle] = not explorer[toggle]
      end
      error(not ok and err or restore_error)
    end
    explorer.pending = false
    return true
  end

  local queue_work

  local function request_status(repo)
    repo.dirty = false
    if not uv.fs_stat(repo.root) then
      return
    end
    repo.running = true
    local started = pcall(
      vim.system,
      {
        'git',
        '--no-optional-locks',
        'status',
        '--porcelain=v1',
        '-z',
        '--untracked-files=all',
        '--ignored=matching',
        '--ignore-submodules=none',
      },
      { cwd = repo.root, timeout = 3000 },
      vim.schedule_wrap(function(result)
        if repos[repo.root] ~= repo then
          return
        end
        repo.running = false
        if result.code == 0 and type(result.stdout) == 'string' then
          if result.stdout ~= repo.stdout then
            repo.stdout = result.stdout
            repo.status = parse_git_status(result.stdout)
            repo.children = children_by_dir(repo.status)
          end
        else
          -- A later filesystem event or fallback can retry; don't loop on failure.
          repo.dirty = false
        end
        queue_work(0)
      end)
    )
    if not started then
      repo.running = false
      queue_work(0)
    end
  end

  local function check(view)
    if view.stamp ~= stamp(view.path) then
      view.pending, view.explorer.pending = true, true
    end
  end

  local function work()
    for _, buf in pairs(windows) do
      local view = views[buf]
      if view and view.watch then
        local repo = view.repo
        if view.watch.dirty then
          check(view)
          if repo then
            repo.dirty = true
          end
        end
        if (not repo or not repo.running and not repo.dirty) and classification_changed(view) then
          view.pending, view.explorer.pending = true, true
        end
      end
    end
    for _, dir in pairs(directories) do
      dir.dirty = false
    end
    for _, repo in pairs(repos) do
      if repo.dirty and not repo.running then
        request_status(repo)
      end
    end
    local explorer = explorers[api.nvim_get_current_tabpage()]
    if explorer and explorer.pending then
      explorer.pending = false
      for _, view in pairs(explorer.views) do
        if view.pending then
          explorer.pending = true
          break
        end
      end
    end
    if explorer and explorer.pending and api.nvim_get_mode().mode == 'n' and MiniFiles.get_explorer_state() then
      local waiting = false
      for _, buf in pairs(windows) do
        local view = views[buf]
        if view and view.explorer == explorer and view.repo and (view.repo.dirty or view.repo.running) then
          waiting = true
        end
      end
      if not waiting then
        refresh(explorer)
      end
    end
    for _, buf in pairs(windows) do
      local view = views[buf]
      if view then
        paint(view)
      end
    end
  end

  queue_work = function(delay)
    timer = timer or assert(uv.new_timer())
    if delay == 0 and timer:is_active() then
      return
    end
    local current = timer
    timer:start(
      delay or 100,
      0,
      vim.schedule_wrap(function()
        if timer == current and not current:is_active() then
          work()
        end
      end)
    )
  end

  local function watch(path, callback)
    local handle = assert(uv.new_fs_event())
    local on_event = vim.schedule_wrap(function(err)
      if not handle:is_closing() then
        callback(err)
      end
    end)
    if handle:start(path, {}, on_event) then
      return handle
    end
    close(handle)
  end

  local function identity(path, include_file)
    local stat = uv.fs_stat(path)
    if stat and stat.type == 'directory' then
      return stat.dev .. ':' .. stat.ino
    end
    if stat and include_file then
      return stamp(path)
    end
  end

  local function directory_watch(path, previous)
    local id = identity(path)
    if previous and previous.id == id and (not id or previous.handle and not previous.broken) then
      return previous
    end
    if previous and previous.handle then
      close(previous.handle)
    end
    local dir = { id = id, dirty = true, last_check = uv.now() }
    if id then
      dir.handle = watch(path, function(err)
        dir.broken, dir.dirty = dir.broken or err ~= nil, true
        queue_work()
      end)
    end
    return dir
  end

  local function close_repo(repo)
    for _, watcher in pairs(repo.watches) do
      close(watcher.handle)
    end
  end

  local function repo_watch(root, previous)
    local marker = root .. '/.git'
    local marker_id = identity(marker, true)
    if previous and previous.marker_id == marker_id then
      for path, watcher in pairs(previous.watches) do
        if watcher.id ~= identity(path) then
          previous.broken = true
        end
      end
      if not previous.broken then
        return previous
      end
    end
    if previous then
      close_repo(previous)
    end
    local repo = { root = root, watches = {}, dirty = true, marker_id = marker_id }
    -- Linked worktrees point to a separate index and a shared Git directory.
    local git = identity(marker) and marker or read_relative(root, '.git', '^gitdir:%s*(.-)%s*$')
    local function add(path)
      local id = identity(path)
      local handle = id and watch(path, function(err)
        repo.broken, repo.dirty = repo.broken or err ~= nil, true
        queue_work()
      end)
      if handle then
        repo.watches[path] = { id = id, handle = handle }
      else
        repo.broken = true
      end
    end
    if git then
      add(git)
      local common = read_relative(git, 'commondir')
      if common and common ~= git then
        add(common)
      end
    end
    return repo
  end

  local function reconcile()
    reconcile_queued = false
    local dirs, roots, shown = {}, {}, {}
    for win, buf in pairs(windows) do
      local view = views[buf]
      if not view or not api.nvim_win_is_valid(win) or api.nvim_win_get_buf(win) ~= buf then
        windows[win] = nil
      else
        local path = view.directory and view.path or parent(view.path)
        shown[buf] = true
        if dirs[path] == nil then
          dirs[path] = has_git and vim.fs.root(path, '.git') or false
          directories[path] = directory_watch(path, directories[path])
        end
        local root = dirs[path] or nil
        if root and not roots[root] then
          repos[root] = repo_watch(root, repos[root])
          roots[root] = true
        end
        local repo = root and repos[root]
        if view.git_root ~= root or view.repo and view.repo ~= repo then
          if view.marks and #view.marks > 0 then
            api.nvim_buf_clear_namespace(view.buf, ns, 0, -1)
          end
          view.paint_tick, view.marks = nil, nil
        end
        view.repo, view.git_root, view.watch = repo, root, directories[path]
        check(view)
      end
    end
    for buf, view in pairs(views) do
      if not shown[buf] then
        view.repo, view.watch, view.painted_children = nil, nil, nil
      end
    end
    for path, dir in pairs(directories) do
      if dirs[path] == nil then
        if dir.handle then
          close(dir.handle)
        end
        directories[path] = nil
      end
    end
    for root, repo in pairs(repos) do
      if not roots[root] then
        close_repo(repo)
        repos[root] = nil
      end
    end
    if next(windows) then
      queue_work(0)
    elseif timer then
      close(timer)
      timer = nil
    end
  end

  local function queue_reconcile()
    if reconcile_queued then
      return
    end
    reconcile_queued = true
    vim.schedule(function()
      if reconcile_queued then
        reconcile()
      end
    end)
  end

  local function forget(explorer)
    explorer.pending = false
    for buf in pairs(explorer.views) do
      views[buf] = nil
    end
    explorers[explorer.tab] = nil
    queue_reconcile()
  end

  local function manual(view, toggle)
    if not MiniFiles.get_explorer_state() then
      return
    end
    if not toggle then
      reconcile()
    end
    if not refresh(view.explorer, toggle) then
      vim.notify('MiniFiles: synchronize or undo pending edits first', vim.log.levels.WARN)
      return
    end
    if not toggle and view.repo and not view.repo.running then
      view.repo.dirty = true
    end
    queue_work(0)
  end

  local function au(event, pattern, callback)
    api.nvim_create_autocmd(event, { group = group, pattern = pattern, callback = callback })
  end

  au('User', 'MiniFilesBufferUpdate', function(args)
    local buf = args.data.buf_id
    local reread = sorted_path
    sorted_path = nil
    local view = views[buf]
    if not view then
      local path = api.nvim_buf_get_name(buf):match '^minifiles://%d+/(.+)$'
      local stat = path and uv.fs_stat(path)
      if not stat then
        return
      end
      local tab = api.nvim_get_current_tabpage()
      local explorer = explorers[tab] or { tab = tab, views = {} }
      explorers[tab] = explorer
      view = { buf = buf, path = path, directory = stat.type == 'directory', explorer = explorer }
      views[buf], explorer.views[buf] = view, view
      if view.directory then
        api.nvim_buf_attach(buf, false, {
          on_lines = function()
            if not updating and explorer.pending then
              queue_work(0)
            end
          end,
        })
        for _, binding in ipairs {
          { 'R', 'Refresh files' },
          { 'g.', 'Toggle dotfiles', 'hide_dots' },
          { 'gI', 'Toggle Git ignored files', 'hide_ignored' },
        } do
          vim.keymap.set('n', binding[1], function()
            manual(view, binding[3])
          end, { buffer = buf, desc = binding[2] })
        end
      end
    end
    if view.directory then
      view.lines = api.nvim_buf_get_lines(buf, 0, -1, false)
      view.clean_tick = api.nvim_buf_get_changedtick(buf)
    end
    if updating or not view.stamp or not view.directory or reread == view.path then
      view.stamp = stamp(view.path)
      view.pending = false
      view.classified, view.inherited = classification(view, cached_repo(view.path))
    end
    if not updating then
      queue_work(0)
    end
  end)

  au('User', 'MiniFilesWindowUpdate', function(args)
    local win, buf = args.data.win_id, args.data.buf_id
    if windows[win] == buf or (not windows[win] and not views[buf]) then
      return
    end
    windows[win] = views[buf] and buf or nil
    queue_reconcile()
  end)
  au('User', 'MiniFilesExplorerClose', function()
    local explorer = explorers[api.nvim_get_current_tabpage()]
    if explorer then
      forget(explorer)
    end
  end)
  au('WinClosed', '*', function(args)
    local win = tonumber(args.match)
    if windows[win] then
      windows[win] = nil
      queue_reconcile()
    end
  end)
  au('TabClosed', '*', function()
    for tab, explorer in pairs(explorers) do
      if not api.nvim_tabpage_is_valid(tab) then
        forget(explorer)
      end
    end
  end)
  au('BufWipeout', '*', function(args)
    local view = views[args.buf]
    if view then
      views[args.buf], view.explorer.views[args.buf] = nil, nil
      queue_reconcile()
    end
  end)
  au({ 'TextChanged', 'InsertLeave', 'TabEnter' }, '*', function(args)
    local explorer = explorers[api.nvim_get_current_tabpage()]
    if not explorer then
      return
    end
    if args.event == 'TabEnter' then
      for _, buf in pairs(windows) do
        local view = views[buf]
        if view and view.explorer == explorer then
          check(view)
        end
      end
    end
    if explorer.pending or views[args.buf] then
      queue_work(0)
    end
  end)
  au('ModeChanged', '*:n', function()
    local explorer = explorers[api.nvim_get_current_tabpage()]
    if explorer and explorer.pending then
      queue_work(0)
    end
  end)
  au('BufWritePost', '*', function(args)
    local repo = cached_repo(parent(api.nvim_buf_get_name(args.buf)))
    if repo then
      repo.dirty = true
      queue_work()
    end
  end)
  au({ 'FocusGained', 'CursorHold' }, '*', function(args)
    local now = uv.now()
    for _, dir in pairs(directories) do
      if args.event == 'FocusGained' or now - dir.last_check >= interval then
        dir.last_check, dir.dirty = now, true
        queue_reconcile()
      end
    end
  end)
end

return M
