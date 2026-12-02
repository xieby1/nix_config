-- Run with the built init.lua and pack-dir; set SNACKS_GIT_LOG_RESULT.
local api = vim.api
local result = assert(vim.env.SNACKS_GIT_LOG_RESULT)
local repo = vim.fn.tempname()
local current
local function git(...)
  local args = { 'git', '-C', repo, '-c', 'core.hooksPath=/dev/null', '-c', 'commit.gpgsign=false' }
  vim.list_extend(args, { ... })
  local out = vim.fn.system(args)
  assert(vim.v.shell_error == 0, out)
  return vim.trim(out)
end
local function wait(fn, label) assert(vim.wait(10000, fn, 20), label) end
local function text(chunks)
  return table.concat(vim.tbl_map(function(chunk) return chunk[1] end, chunks))
end
local function run()
  vim.fn.mkdir(repo, 'p')
  git('init', '-q', '-b', 'main')
  git('config', 'user.name', 'xieby1')
  git('config', 'user.email', 'test@example.invalid')
  vim.fn.writefile({ 'root contents' }, repo .. '/root.txt')
  git('add', '.')
  git('commit', '-qm', 'root subject 张三')
  local root_hash = git('rev-parse', 'HEAD')
  git('switch', '-qc', 'side')
  vim.fn.writefile({ 'side contents' }, repo .. '/side.txt')
  git('add', '.')
  git('commit', '-qm', 'side subject\n\nCo-authored-by: DeepSeek Flash <ai@example.invalid>')
  git('switch', '-q', 'main')
  vim.fn.writefile({ 'main contents' }, repo .. '/main.txt')
  git('add', '.')
  git('commit', '-qm', 'main subject')
  git('merge', '--no-ff', '-qm', 'merge subject', 'side')
  current = Snacks.picker.git_log({ cwd = repo })
  wait(function()
    return not current.finder:running() and not current.matcher:running() and #current:items() == 4
  end, 'exported commits')
  local items = current:items()
  assert(items[1].commit == git('rev-parse', 'HEAD'), 'native commit ordering')
  local graph = ''
  for _, item in ipairs(items) do
    assert(#item.commit == 40 and item.version == 1, 'export schema')
    assert(not item.text:find('\27', 1, true), 'searchable text contains ANSI')
    local chunks = current.opts.format(item, current)
    local plain = text(chunks)
    assert(plain == item.line:gsub('\27%[[%d;]*m', ''), 'rendered line differs from LazyGit')
    assert(not plain:find('\27', 1, true), 'ANSI not removed')
    graph = graph .. plain
    for _, chunk in ipairs(chunks) do
      assert(type(chunk[2]) == 'string' and api.nvim_get_hl(0, {name=chunk[2]}), 'colour group')
    end
  end
  assert(graph:find('┐', 1, true) or graph:find('╮', 1, true) or graph:find('┬', 1, true), 'merge lane absent')
  local format = current.opts.format
  local probe = { line = '\27[38;2;12;34;56;1mRGB\27[0m plain\27[38;5;196m indexed\27[0m' }
  local chunks = format(probe, current)
  local hl = api.nvim_get_hl(0, { name = chunks[1][2], link = false })
  assert(hl.fg == 0x0c2238 and hl.bold and not hl.bg, 'RGB/bold conversion')
  assert(vim.tbl_isempty(api.nvim_get_hl(0, {name=chunks[2][2], link=false})), 'SGR reset')
  assert(api.nvim_get_hl(0, {name=chunks[3][2], link=false}).fg == 0xff0000, 'indexed conversion')
  vim.cmd('colorscheme ' .. vim.g.colors_name)
  assert(api.nvim_get_hl(0, {name=format(probe, current)[1][2], link=false}).fg == 0x0c2238, 'theme reload')
  wait(function() return current.shown and current.preview.item end, 'picker visible')
  local index
  for i, item in ipairs(items) do if item.commit == root_hash then index = i end end
  current.list:move(assert(index), true)
  wait(function() return current:current().commit == root_hash end, 'root selected')
  current:show_preview()
  wait(function()
    local buf = current.preview.win.buf
    return buf and api.nvim_buf_is_valid(buf)
      and table.concat(api.nvim_buf_get_lines(buf,0,-1,false),'\n'):find('root contents',1,true)
  end, 'commit preview')
  current.input:set('DeepSeek')
  current:find({ refresh = false })
  wait(function() return #current:items() == 1 end, 'co-author search')
  assert(current:current().text:find('side subject',1,true), 'filtered commit identity')
  current:close()
  current = nil
end
vim.schedule(function()
  local ok, err = xpcall(run, debug.traceback)
  if current then current:close() end
  vim.fn.writefile(vim.split(ok and 'PASS' or err, '\n'), result)
  vim.fn.delete(repo, 'rf')
  vim.cmd(ok and 'qa!' or 'cquit 1')
end)
