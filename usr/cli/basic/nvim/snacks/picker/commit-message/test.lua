-- Run with the built Home Manager init.lua and pack-dir.
-- Set SNACKS_COMMIT_MESSAGE_RESULT to a temporary result path, then :luafile this file.
local result = assert(vim.env.SNACKS_COMMIT_MESSAGE_RESULT)

local function run()
  local commit_message = require('snacks.picker.format').commit_message
  for _, type in ipairs({ 'chore', 'bot', 'build', 'ci', 'style', 'test', 'feat', 'fix', 'config', 'other' }) do
    local chunks = commit_message({ msg = type .. '(ui): description' }, {})
    assert(#chunks == 5, type .. ' chunk count: ' .. vim.inspect(chunks))
    assert(chunks[1][2] == 'SnacksPickerGitType', type .. ' type highlighting')
    assert(chunks[2][2] == 'SnacksPickerGitScope', type .. ' scope highlighting')
    assert(chunks[5][2] == 'SnacksPickerGitMsg', type .. ' description highlighting')
  end
end

local ok, err = xpcall(run, debug.traceback)
vim.fn.writefile(vim.split(ok and 'PASS' or err, '\n'), result)
vim.cmd(ok and 'qa!' or 'cquit 1')
