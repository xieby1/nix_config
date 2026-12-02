-- Run in a real terminal, with only the built plugin (not the activated pack tree):
-- GS_PLUGIN=/nix/store/...-vimplugin-gitsigns.nvim GS_RESULT=/tmp/gs-result \
--   nvim --clean -n -u NONE -c 'luafile /absolute/path/gitsigns-unified.test.lua'
local api = vim.api
local repo = vim.fn.tempname()
local result = assert(vim.env.GS_RESULT)
vim.opt.rtp:prepend(assert(vim.env.GS_PLUGIN))
vim.o.number = true
vim.o.signcolumn = 'number'
vim.o.swapfile = false
vim.o.more = false
vim.o.laststatus = 0
local gs = require('gitsigns')

local function git(...)
  local out = vim.fn.system(vim.list_extend({ 'git', '-C', repo }, { ... }))
  assert(vim.v.shell_error == 0, out)
  return out
end

local function wait(predicate, message)
  assert(vim.wait(5000, predicate, 20), message)
end

local function rows(win)
  vim.cmd('redraw!')
  local pos = api.nvim_win_get_position(win)
  local ret = {}
  for row = pos[1] + 1, pos[1] + api.nvim_win_get_height(win) do
    local text = ''
    for col = pos[2] + 1, pos[2] + api.nvim_win_get_width(win) do
      text = text .. vim.fn.screenstring(row, col)
    end
    ret[#ret + 1] = text
  end
  return ret
end

local function line(win, text)
  for _, row in ipairs(rows(win)) do
    if row:find(text, 1, true) then
      return row
    end
  end
  error('Not visible: ' .. text .. '\n' .. table.concat(rows(win), '\n'))
end

local function marker(win, text, sign)
  local prefix = line(win, text):match('^(.-)' .. text)
  assert(prefix:find(sign, 1, true), text .. ': expected ' .. sign .. ', got ' .. prefix)
end

local function run()
  vim.fn.mkdir(repo, 'p')
  git('init', '-q')
  git('config', 'user.name', 'Test')
  git('config', 'user.email', 'test@example.invalid')
  local base = {}
  for i = 1, 60 do base[i] = 'line' .. i .. '_' end
  vim.fn.writefile(base, repo .. '/file.txt')
  git('add', '.')
  git('commit', '-qm', 'base')
  local index = vim.deepcopy(base)
  index[10] = 'STAGED'
  vim.fn.writefile(index, repo .. '/file.txt')
  git('add', '.')
  local work = vim.deepcopy(index)
  work[3] = 'WORK'
  table.remove(work, 6)
  work[#work + 1] = 'ADDED'
  vim.fn.writefile(work, repo .. '/file.txt')
  gs.setup({
    numhl = true, linehl = true, update_debounce = 20,
    signs = { change = { text = 'W' }, add = { text = 'A' } },
    signs_staged = { change = { text = 'S' } },
  })
  vim.cmd.edit(repo .. '/file.txt')
  wait(function() return #(gs.get_hunks() or {}) == 3 end, 'attach')
  local normal = api.nvim_get_current_win()
  vim.cmd('vsplit')
  local unified = api.nvim_get_current_win()
  local U = require('gitsigns.unified')
  local function open(base_ref)
    gs.diffthis(base_ref, { unified = true })
    wait(function() local v = U.get_view(); return v and v.hunks end, 'unified render')
  end
  local function close()
    gs.diffthis(nil, { unified = true })
    wait(function() return not U.get_view() end, 'unified close')
  end
  open()
  marker(unified, 'WORK', '+')
  marker(unified, 'line3_', '-')
  marker(unified, 'line6_', '-')
  marker(normal, 'WORK', 'W')
  wait(function() return line(normal, 'STAGED'):find('S.*STAGED') end, 'staged signs')
  assert(not line(unified, 'STAGED'):find('S.*STAGED'), 'staged sign leaked into index comparison')
  vim.cmd('belowright split')
  local extra = api.nvim_get_current_win()
  marker(extra, 'WORK', 'W')
  api.nvim_win_close(extra, true)
  api.nvim_set_current_win(unified)
  local function tail(win)
    api.nvim_win_call(win, function() vim.cmd('normal! G') end)
  end
  tail(unified)
  marker(unified, 'ADDED', '+')
  tail(normal)
  marker(normal, 'ADDED', 'A')
  for _, win in ipairs({ normal, unified }) do
    api.nvim_win_call(win, function() vim.cmd('normal! gg') end)
  end
  close()
  marker(unified, 'WORK', 'W')
  open('HEAD')
  marker(unified, 'STAGED', '+')
  close()

  -- Pure deletion: automatic gutters still need a slot for a virtual minus.
  api.nvim_buf_set_lines(0, 0, -1, false, vim.list_slice(index, 2))
  for _, scl in ipairs({ 'number', 'auto', 'auto:3', 'yes:3' }) do
    vim.wo.signcolumn = scl
    open()
    marker(unified, 'line1_', '-')
    close()
    assert(vim.wo.signcolumn == scl, 'signcolumn not restored: ' .. scl)
  end
  vim.wo.number = false
  vim.wo.signcolumn = 'number'
  open()
  marker(unified, 'line1_', '-')
  close()
  assert(vim.wo.signcolumn == 'number')
  vim.wo.number = true
  vim.wo.signcolumn = 'auto'
  open()
  vim.wo.signcolumn = 'yes:2'
  close()
  assert(vim.wo.signcolumn == 'yes:2', 'user signcolumn change lost')
  api.nvim_buf_set_lines(0, 0, -1, false, work)
  wait(function() return #(gs.get_hunks() or {}) == 3 end, 'edit refresh')
  vim.wo.signcolumn = 'auto:3'
  open()
  local diagnostic = api.nvim_create_namespace('test_diagnostics')
  api.nvim_buf_set_extmark(0, diagnostic, 2, 0, { sign_text = '!', priority = 20 })
  api.nvim_buf_set_extmark(0, diagnostic, 2, 0, { sign_text = 'B', priority = 15 })
  marker(unified, 'WORK', '!')
  marker(unified, 'WORK', 'B')
  marker(unified, 'WORK', '+')
  marker(normal, 'WORK', '!')
  api.nvim_buf_clear_namespace(0, diagnostic, 0, -1)

  -- Editing an open unified view must move/recompute its markers.
  api.nvim_buf_set_lines(0, 2, 3, false, { 'EDITED', 'INSERTED' })
  wait(function()
    local v = U.get_view()
    return v and v.hunks and vim.iter(v.hunks):any(function(hunk)
      return vim.tbl_contains(hunk.added.lines, 'INSERTED')
    end)
  end, 'open-view edit')
  marker(unified, 'EDITED', '+')
  marker(unified, 'INSERTED', '+')
  marker(normal, 'EDITED', 'W')

  local config = require('gitsigns.config')
  config.build({ signs_unified = { add = { text = '>' }, delete = { text = '<' } } })
  marker(unified, 'EDITED', '>')
  marker(unified, 'line3_', '<')
  assert(not config.schema.signs_unified.type({ add = { text = 'long' } }))
  assert(not config.schema.signs_unified.type({ delete = { text = '\n' } }))
  close()
  marker(unified, 'EDITED', 'W')
  assert(git('show', ':file.txt') == table.concat(index, '\n') .. '\n', 'index modified')
end

vim.schedule(function()
  local ok, err = xpcall(run, debug.traceback)
  vim.fn.writefile(vim.split(ok and 'PASS' or err, '\n'), result)
  vim.fn.delete(repo, 'rf')
  vim.cmd(ok and 'qa!' or 'cquit 1')
end)
