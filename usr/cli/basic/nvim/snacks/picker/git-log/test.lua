-- Run with the built Home Manager init.lua and pack-dir in an isolated real terminal.
-- Set SNACKS_GIT_LOG_RESULT to a temporary result path, then :luafile this file.
local api = vim.api
local repo = vim.fn.tempname()
local result = assert(vim.env.SNACKS_GIT_LOG_RESULT)
local current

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
    expected[git('rev-parse', '--short', 'HEAD')] = fixture
  end
  -- A file rename must retain the original path in historical previews.
  git('mv', 'file.txt', 'renamed.txt')
  git('commit', '-qm', 'chore: rename')
  expected[git('rev-parse', '--short', 'HEAD')] = { 'chore: rename', 'xieby1', '', {} }
  vim.cmd.edit(repo .. '/renamed.txt')
  api.nvim_win_set_cursor(0, { 1, 0 })

  for _, source in ipairs({ 'git_log', 'git_log_file', 'git_log_line' }) do
    current = Snacks.picker[source]({ cwd = repo })
    wait(function()
      return not current.finder:running() and not current.matcher:running() and #current:items() > 0
    end, source .. ' finder')
    local items = current:items()
    assert(#items == (source == 'git_log_line' and 5 or 6), source .. ' count: ' .. #items)
    local subject_start
    for _, item in ipairs(items) do
      local fixture = assert(expected[item.commit], item.commit)
      assert(item.msg == fixture[1] and item.author == fixture[2], 'field parsing')
      assert(vim.deep_equal(item.coauthors, fixture[4]), vim.inspect(item.coauthors))
      assert(not item.text:find('\0', 1, true), 'binary search text')
      for _, coauthor in ipairs(item.coauthors) do
        assert(item.text:find(coauthor, 1, true), 'co-author is not searchable')
      end
      local chunks = current.opts.format(item, current)
      assert(vim.fn.strdisplaywidth(chunks[2][1]) == 8, 'hash width')
      assert(vim.fn.strdisplaywidth(chunks[4][1]) >= 16, 'date width')
      assert(vim.fn.strdisplaywidth(chunks[6][1]) == 6, 'author width')
      assert(vim.fn.strdisplaywidth(chunks[8][1]) == 4, 'co-author width')
      if #item.coauthors == 0 then assert(chunks[8][1] == '    ', 'empty co-author column') end
      local prefix = ''
      for i = 1, 9 do prefix = prefix .. chunks[i][1] end
      local col = vim.fn.strdisplaywidth(prefix)
      subject_start = subject_start or col
      assert(col == subject_start, 'misaligned subjects')
      local subject = require('snacks.picker.format').commit_message(item, current)
      Snacks.picker.highlight.fix_offset(subject, #prefix)
      assert(vim.deep_equal(vim.list_slice(chunks, 10), subject), 'subject highlighting')
    end
    -- Check truncation for wide names and dates longer than the minimum.
    local sample = vim.deepcopy(items[1])
    sample.author, sample.coauthors, sample.date = '张三李四王五', { '张三李四' }, string.rep('D', 20)
    local chunks = current.opts.format(sample, current)
    assert(chunks[6][1] == '张三… ' and chunks[8][1] == '张… ', 'wide-name truncation')
    assert(chunks[4][1] == sample.date, 'long date truncated')
    sample.author, sample.coauthors = 'xieby1', { 'Jane' }
    chunks = current.opts.format(sample, current)
    assert(chunks[6][1] == 'xieby1' and chunks[8][1] == 'Jane', 'exact-width truncation')

    sample.author, sample.coauthors = 'DeepSeek Flash', { 'DeepSeek Flash' }
    chunks = current.opts.format(sample, current)
    local first_color = chunks[6][2]
    assert(first_color == chunks[8][2], 'same name differs between columns')
    assert(chunks[6][1] ~= chunks[8][1], 'test must exercise different truncation widths')
    sample.author = 'DeepSeek Other'
    local other = current.opts.format(sample, current)
    assert(other[6][1] == chunks[6][1], 'test names must share a visible prefix')
    assert(other[6][2] ~= first_color, 'colour was derived from truncated text')
    sample.author, sample.coauthors = 'Jane, Doe', { 'Jane', 'Doe' }
    chunks = current.opts.format(sample, current)
    assert(chunks[6][2] == chunks[8][2], 'co-authors must use the joined full text')
    local saved = chunks[6][2]
    vim.cmd('colorscheme ' .. vim.g.colors_name)
    assert(current.opts.format(sample, current)[6][2] == saved, 'theme reload changed name mapping')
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
end

vim.schedule(function()
  local ok, err = xpcall(run, debug.traceback)
  if current then current:close() end
  vim.fn.writefile(vim.split(ok and 'PASS' or err, '\n'), result)
  vim.fn.delete(repo, 'rf')
  vim.cmd(ok and 'qa!' or 'cquit 1')
end)
