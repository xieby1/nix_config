-- Run with the configured Neovim: nvim -i NONE --headless -l path/to/test.lua
vim.cmd('filetype plugin on')
local api = vim.api
local dir = vim.fs.dirname(debug.getinfo(1, 'S').source:sub(2))
dofile(dir .. '/main.lua')
local ns = api.nvim_get_namespaces().CommentsAs
local function buffer(ft, lines)
  local b = api.nvim_create_buf(true, false)
  api.nvim_buf_set_lines(b, 0, -1, false, lines)
  vim.bo[b].filetype = ft
  return b
end
local function marks(b)
  return api.nvim_buf_get_extmarks(b, ns, 0, -1, { details = true })
end
local function has(b, row, col, group)
  for _, m in ipairs(marks(b)) do
    if m[2] == row and m[3] <= col and col < m[4].end_col and m[4].hl_group == group then return true end
  end
  return false
end

local rust = buffer('rust', { '/// ```lua', '/// return 42', '/// ```', 'fn main() { println!("/* # not a comment */"); }' })
local typst = buffer('typst', { '/* # Heading */', '```lua', 'return 1', '```', '/// ```lua', '/// return 42', '/// ```' })
local parser = assert(vim.treesitter.get_parser(typst))
local tick = api.nvim_buf_get_changedtick(rust)
assert(vim.fn.execute('CommentsAs'):match('markdown'))
assert(has(rust, 1, 11, '@number.lua') and not has(rust, 1, 0, '@number.lua'))
assert(has(typst, 0, 5, '@markup.heading.1.markdown') and has(typst, 5, 11, '@number.lua'))
for _, m in ipairs(marks(rust)) do assert(m[2] < 3 and m[3] >= 4) end
local python = buffer('python', { '# # New buffer' })
assert(has(python, 0, 4, '@markup.heading.1.markdown'))
local c = buffer('c', { '/**', ' * ```lua', ' * return 42', ' * ```', ' */' })
assert(has(c, 2, 10, '@number.lua') and not has(c, 2, 1, '@number.lua'))
local sv = buffer('systemverilog', { '// # New buffer', 'module m; endmodule' })
assert(has(sv, 0, 6, '@markup.heading.1.markdown') and not has(sv, 0, 0, '@markup.heading.1.markdown'))
vim.cmd.CommentsAs('typst')
assert(not has(typst, 0, 5, '@markup.heading.1.markdown'))
api.nvim_buf_set_lines(typst, 0, 1, false, { '/* = Heading */' })
api.nvim_exec_autocmds('TextChanged', { buffer = typst })
assert(has(typst, 0, 5, '@markup.heading.1.typst') or has(typst, 0, 5, '@markup.heading.typst'))
local before = marks(typst)
vim.cmd.CommentsAs('typst')
assert(vim.deep_equal(before, marks(typst)) and not pcall(vim.cmd.CommentsAs, 'invalid'))
parser:parse(true)
assert(parser:children().lua, 'native Typst raw block lost its Lua injection')
vim.cmd.CommentsAs('off')
for _, b in ipairs({ rust, typst, python, c, sv }) do assert(#marks(b) == 0) end
assert(api.nvim_buf_get_changedtick(rust) == tick and vim.bo[rust].modified)
print('CommentsAs: OK')
