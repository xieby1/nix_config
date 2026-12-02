-- Run with the built Home Manager init.lua and pack-dir in an isolated real terminal.
-- Set SNACKS_GIT_LOG_RESULT to a temporary result path, then :luafile this file.
local api = vim.api
local repo = vim.fn.tempname()
local result = assert(vim.env.SNACKS_GIT_LOG_RESULT)
local current
local system = vim.system
local col = { hash = 1, date = 3, author = 5, coauthor = 7, graph = 9, refs = 10, subject = 12 }

local function git(...)
  local args = { 'git', '-C', repo, '-c', 'core.hooksPath=/dev/null', '-c', 'commit.gpgsign=false' }
  vim.list_extend(args, { ... })
  local out = vim.fn.system(args)
  assert(vim.v.shell_error == 0, out)
  return vim.trim(out)
end

local function wait(predicate, label)
  assert(vim.wait(10000, predicate, 20), label)
end

local function run()
  vim.fn.mkdir(repo, 'p')
  git('init', '-q')
  git('config', 'user.name', 'xieby1')
  git('config', 'user.email', 'test@example.invalid')
  local fixtures = {
    { 'fix: plain', 'xieby1', '', {} },
    { 'feat(ui): punctuation (today) <author> #42', 'Name (odd) 张三',
      'Co-authored-by: Jane, Doe <jane@example.invalid>', { 'Jane, Doe' } },
    { 'fix: multiple', 'A',
      'cO-AuThOrEd-By: 张三 <zhang@example.invalid>\nCo-Authored-By: DeepSeek Flash <ai@example.invalid>',
      { '张三', 'DeepSeek Flash' } },
    { 'fix: folded', 'Long Author Name',
      'Co-authored-by: Jane\n Doe <jane@example.invalid>', { 'Jane Doe' } },
    { 'fix: prose', '李小龙张三',
      'Co-authored-by: Not a trailer <no@example.invalid>\n\nThis is prose.', {} },
  }
  local expected = {}
  for i, fixture in ipairs(fixtures) do
    vim.fn.writefile({ 'version ' .. i, 'unchanged' }, repo .. '/file.txt')
    git('add', '.')
    git('commit', '-qm', fixture[1] .. '\n\n' .. fixture[3], '--author=' .. fixture[2] .. ' <author@example.invalid>')
    expected[git('rev-parse', 'HEAD')] = fixture
  end
  -- A file rename must retain the original path in historical previews.
  git('mv', 'file.txt', 'renamed.txt')
  git('commit', '-qm', 'chore: rename')
  expected[git('rev-parse', 'HEAD')] = { 'chore: rename', 'xieby1', '', {} }
  vim.cmd.edit(repo .. '/renamed.txt')
  api.nvim_win_set_cursor(0, { 1, 0 })

  for _, source in ipairs({ 'git_log', 'git_log_file', 'git_log_line' }) do
    current = Snacks.picker[source]({ cwd = repo })
    wait(function()
      return not current.finder:running() and not current.matcher:running() and #current:items() > 0
    end, source .. ' finder')
    local items = current:items()
    assert(#items == (source == 'git_log_line' and 5 or 6), source .. ' count: ' .. #items)
    local graph_start
    for _, item in ipairs(items) do
      local fixture = assert(expected[item.commit], item.commit)
      assert(item.msg == fixture[1] and item.author == fixture[2], 'field parsing')
      assert(item.date == git('show', '-s', '--format=%cd', '--date=format-local:%Y.%m.%d %H:%M', item.commit),
        'local committer date parsing')
      assert(vim.deep_equal(item.coauthors, fixture[4]), vim.inspect(item.coauthors))
      assert(not item.text:find('\0', 1, true), 'binary search text')
      for _, coauthor in ipairs(item.coauthors) do
        assert(item.text:find(coauthor, 1, true), 'co-author is not searchable')
      end
      local chunks = current.opts.format(item, current)
      assert(chunks[col.hash][1] == item.commit:sub(1, 8), 'display hash')
      assert((item.graph == '○' or item.graph == '◇…')
        and chunks[col.graph][1] == item.graph, 'linear history graph')
      assert(not item.text:find(item.graph, 1, true), 'search includes graph')
      assert(chunks[col.refs][1] == item.refs, 'ref placement')
      assert(item.pushed == nil and chunks[col.hash][2] == 'SnacksPickerGitCommit', 'no upstream must be unknown')
      assert(vim.fn.strdisplaywidth(chunks[col.date][1]) >= 16, 'date width')
      assert(vim.fn.strdisplaywidth(chunks[col.author][1]) == 6, 'author width')
      assert(vim.fn.strdisplaywidth(chunks[col.coauthor][1]) == 4, 'co-author width')
      if #item.coauthors == 0 then assert(chunks[col.coauthor][1] == '    ', 'empty co-author column') end
      local prefix = ''
      for i = 1, col.graph - 1 do prefix = prefix .. chunks[i][1] end
      local offset = vim.fn.strdisplaywidth(prefix)
      graph_start = graph_start or offset
      assert(offset == graph_start, 'misaligned graph lanes')
      prefix = prefix .. item.graph .. item.refs .. ' '
      local subject = require('snacks.picker.format').commit_message(item, current)
      Snacks.picker.highlight.fix_offset(subject, #prefix)
      assert(vim.deep_equal(vim.list_slice(chunks, col.subject), subject), 'subject highlighting')
    end
    -- Check truncation for wide names and dates longer than the minimum.
    local sample = vim.deepcopy(items[1])
    sample.author, sample.coauthors, sample.date = '张三李四王五', { '张三李四' }, string.rep('D', 20)
    local chunks = current.opts.format(sample, current)
    assert(chunks[col.author][1] == '张三… ' and chunks[col.coauthor][1] == '张… ', 'wide-name truncation')
    assert(chunks[col.date][1] == sample.date, 'long date truncated')
    sample.date = os.date('%Y.%m.%d') .. ' 09:07'
    assert(vim.trim(current.opts.format(sample, current)[col.date][1]) == '09:07', 'today must show only time')
    sample.date = '2001.02.03 04:05'
    assert(current.opts.format(sample, current)[col.date][1] == '2001.02.03 04:05', 'older date must retain date and time')
    sample.date = '2099.02.03 04:05'
    assert(current.opts.format(sample, current)[col.date][1] == '2099.02.03 04:05', 'future date must retain date and time')
    sample.author, sample.coauthors = 'xieby1', { 'Jane' }
    chunks = current.opts.format(sample, current)
    assert(chunks[col.author][1] == 'xieby1' and chunks[col.coauthor][1] == 'Jane', 'exact-width truncation')

    sample.author, sample.coauthors = 'DeepSeek Flash', { 'DeepSeek Flash' }
    chunks = current.opts.format(sample, current)
    local first_color = chunks[col.author][2]
    assert(first_color == chunks[col.coauthor][2], 'same name differs between columns')
    assert(chunks[col.author][1] ~= chunks[col.coauthor][1], 'test must exercise different truncation widths')
    sample.author = 'DeepSeek Other'
    local other = current.opts.format(sample, current)
    assert(other[col.author][1] == chunks[col.author][1], 'test names must share a visible prefix')
    assert(other[col.author][2] ~= first_color, 'colour was derived from truncated text')
    sample.author, sample.coauthors = 'Jane, Doe', { 'Jane', 'Doe' }
    chunks = current.opts.format(sample, current)
    assert(chunks[col.author][2] == chunks[col.coauthor][2], 'co-authors must use the joined full text')
    local saved = chunks[col.author][2]
    vim.cmd('colorscheme ' .. vim.g.colors_name)
    assert(current.opts.format(sample, current)[col.author][2] == saved, 'theme reload changed name mapping')
    local colors = {}
    for i = 1, 6 do
      local hl = api.nvim_get_hl(0, { name = 'SnacksGitLogAuthor' .. i, link = false })
      assert(hl.fg and not hl.bg and not hl.reverse, 'author colour must be foreground-only')
      colors[hl.fg] = true
    end
    assert(vim.tbl_count(colors) > 1, 'palette has no distinct colours')

    wait(function() return current.shown and current.preview.item ~= nil end, source .. ' shown')
    current.list:move(#items, true)
    wait(function() return current:current().msg == 'fix: plain' end, source .. ' selection')
    current:show_preview()
    local preview_text = ''
    local ready = vim.wait(10000, function()
      local buf = current.preview.win.buf
      preview_text = buf and api.nvim_buf_is_valid(buf)
        and table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), '\n') or ''
      return preview_text:find('version 1', 1, true)
    end, 20)
    assert(ready, source .. ' historical preview: ' .. preview_text .. '\n'
      .. api.nvim_exec2('messages', { output = true }).output)
    vim.cmd('redraw!')
    current.input:set('DeepSeek')
    current:find({ refresh = false })
    wait(function()
      local filtered = current:items()
      return #filtered == 1 and filtered[1].msg == 'fix: multiple'
    end, source .. ' co-author search')
    current:close()
    current = nil
    vim.wait(50)
  end

  local branch = git('branch', '--show-current')
  local upstream = 'refs/remotes/origin/tracked'
  local pushed = {}
  for hash in git('rev-list', 'HEAD~2'):gmatch('%x+') do pushed[hash] = true end
  local function check_status(label, known, refresh)
    for _, source in ipairs({ 'git_log', 'git_log_file', 'git_log_line' }) do
      current = Snacks.picker[source]({ cwd = repo })
      wait(function()
        return not current.finder:running() and not current.matcher:running() and #current:items() > 0
      end, label .. ' ' .. source)
      for _, item in ipairs(current:items()) do
        local expected_status
        if known then expected_status = pushed[item.commit] == true end
        assert(item.pushed == expected_status, label .. ' ' .. item.msg .. ': ' .. tostring(item.pushed))
        local color = current.opts.format(item, current)[col.hash][2]
        assert(color == (expected_status == true and 'DiagnosticWarn'
          or expected_status == false and 'DiagnosticError' or 'SnacksPickerGitCommit'), label .. ' hash colour')
      end
      if refresh then
        git('update-ref', upstream, 'HEAD')
        current:find({ refresh = true })
        wait(function()
          return not current.finder:running() and not current.matcher:running() and #current:items() > 0
            and vim.iter(current:items()):all(function(item) return item.pushed == true end)
        end, source .. ' upstream refresh')
        git('update-ref', upstream, 'HEAD~2')
      end
      current:close()
      current = nil
      vim.wait(50)
    end
  end
  -- No network operations: these refs stand in for the last fetched remote state.
  git('remote', 'add', 'origin', repo .. '/unused-remote')
  git('config', 'branch.' .. branch .. '.remote', 'origin')
  git('config', 'branch.' .. branch .. '.merge', 'refs/heads/tracked')
  git('update-ref', upstream, 'HEAD~2')
  git('update-ref', 'refs/remotes/other/main', 'HEAD')
  check_status('ahead of selected upstream', true, true)
  local diverged = git('commit-tree', 'HEAD^{tree}', '-p', 'HEAD~2', '-m', 'remote-only commit')
  git('update-ref', upstream, diverged)
  check_status('diverged upstream', true)
  local ahead = git('commit-tree', 'HEAD^{tree}', '-p', 'HEAD', '-m', 'remote ahead')
  git('update-ref', upstream, ahead)
  for hash in pairs(expected) do pushed[hash] = true end
  check_status('behind upstream', true)
  git('update-ref', '-d', upstream)
  check_status('missing upstream ref', false)
  git('update-ref', upstream, 'HEAD')
  git('checkout', '--detach', '-q')
  check_status('detached HEAD', false)

  -- Closing a picker must cancel a slow upstream query without blocking the UI.
  local started, exited
  vim.system = function(cmd, opts, callback)
    if cmd[1] == 'git' and cmd[2] == 'rev-list' then
      started = true
      return system({ 'sleep', '30' }, opts, function(out)
        exited = out
        callback(out)
      end)
    end
    return system(cmd, opts, callback)
  end
  current = Snacks.picker.git_log_file({ cwd = repo })
  wait(function() return started end, 'upstream query started')
  local responsive = false
  vim.defer_fn(function() responsive = true end, 20)
  wait(function() return responsive end, 'responsive during upstream query')
  current:close()
  current = nil
  wait(function() return exited ~= nil end, 'upstream query cancelled')
  assert(exited.code ~= 0 or exited.signal ~= 0, 'slow upstream query was not killed')
  vim.system = system

  local base = git('rev-parse', 'HEAD')
  local left = git('commit-tree', 'HEAD^{tree}', '-p', base, '-m', 'left')
  local right = git('commit-tree', 'HEAD^{tree}', '-p', base, '-m', 'right')
  local merge = git('commit-tree', 'HEAD^{tree}', '-p', left, '-p', right, '-m', 'merge')
  git('checkout', '--detach', '-q', merge)
  current = Snacks.picker.git_log({ cwd = repo })
  wait(function() return #current:items() == 9 end, 'merge history')
  local items = current:items()
  for i, graph in ipairs({ '●─╮', '│ ○', '○─╯', '○' }) do
    assert(items[i].graph == graph, 'merge row ' .. i .. ': ' .. items[i].graph)
  end
  assert(items[1].refs:find('HEAD', 1, true), 'missing HEAD decoration')
end

vim.schedule(function()
  local ok, err = xpcall(run, debug.traceback)
  if current then current:close() end
  vim.system = system
  vim.fn.writefile(vim.split(ok and 'PASS' or err, '\n'), result)
  vim.fn.delete(repo, 'rf')
  vim.cmd(ok and 'qa!' or 'cquit 1')
end)
