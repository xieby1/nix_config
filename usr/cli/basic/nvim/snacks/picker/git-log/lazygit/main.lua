local M = {}
local groups = {}
local basic = {
  '#000000', '#800000', '#008000', '#808000', '#000080', '#800080', '#008080', '#c0c0c0',
  '#808080', '#ff0000', '#00ff00', '#ffff00', '#0000ff', '#ff00ff', '#00ffff', '#ffffff',
}

local function color(index)
  if index < 16 then
    return vim.g['terminal_color_' .. index] or basic[index + 1]
  elseif index < 232 then
    local levels = { 0, 95, 135, 175, 215, 255 }
    index = index - 16
    return string.format('#%02x%02x%02x', levels[math.floor(index / 36) + 1],
      levels[math.floor(index / 6) % 6 + 1], levels[index % 6 + 1])
  end
  local gray = 8 + (index - 232) * 10
  return string.format('#%02x%02x%02x', gray, gray, gray)
end

local function highlight(style)
  local key = vim.inspect(style)
  if not groups[key] then
    local name = 'SnacksLazygit' .. vim.fn.sha256(key):sub(1, 16)
    vim.api.nvim_set_hl(0, name, style)
    groups[key] = name
  end
  return groups[key]
end

vim.api.nvim_create_autocmd('ColorScheme', {
  group = vim.api.nvim_create_augroup('SnacksLazygit', { clear = true }),
  callback = function() groups = {} end,
})

-- LazyGit's rendered lines use SGR escapes, never cursor-motion sequences.
function M.format(item)
  local chunks, style, offset = {}, {}, 1
  while offset <= #item.line do
    local first, last, codes = item.line:find('\27%[([%d;]*)m', offset)
    local text = item.line:sub(offset, first and first - 1 or #item.line)
    if text ~= '' then chunks[#chunks + 1] = { text, highlight(style) } end
    if not first then break end
    local values = vim.split(codes, ';', { plain = true })
    local i = 1
    while i <= #values do
      local n = tonumber(values[i]) or 0
      if n == 0 then style = {}
      elseif n == 1 then style.bold = true
      elseif n == 3 then style.italic = true
      elseif n == 4 then style.underline = true
      elseif n == 7 then style.reverse = true
      elseif n == 9 then style.strikethrough = true
      elseif n == 22 then style.bold = nil
      elseif n == 23 then style.italic = nil
      elseif n == 24 then style.underline = nil
      elseif n == 27 then style.reverse = nil
      elseif n == 29 then style.strikethrough = nil
      elseif n == 39 then style.fg = nil
      elseif n == 49 then style.bg = nil
      elseif n >= 30 and n <= 37 then style.fg = color(n - 30)
      elseif n >= 90 and n <= 97 then style.fg = color(n - 90 + 8)
      elseif n >= 40 and n <= 47 then style.bg = color(n - 40)
      elseif n >= 100 and n <= 107 then style.bg = color(n - 100 + 8)
      elseif n == 38 or n == 48 then
        local attr = n == 38 and 'fg' or 'bg'
        if values[i + 1] == '2' and values[i + 4] then
          style[attr] = string.format('#%02x%02x%02x', tonumber(values[i + 2]), tonumber(values[i + 3]), tonumber(values[i + 4]))
          i = i + 4
        elseif values[i + 1] == '5' and values[i + 2] then
          style[attr] = color(tonumber(values[i + 2]))
          i = i + 2
        end
      end
      i = i + 1
    end
    offset = last + 1
  end
  return chunks
end

function M.finder(binary, author_width, coauthor_width)
  return function(opts, ctx)
    local cwd = Snacks.git.get_root(opts.cwd or ctx:cwd()) or opts.cwd or ctx:cwd()
    return require('snacks.picker.source.proc').proc(ctx:opts({
      cmd = binary,
      cwd = cwd,
      args = { 'commits', '--hash-width', '8', '--author-width', tostring(author_width),
        '--coauthor-width', tostring(coauthor_width), '--date-format', '2006.01.02 15:04',
        '--today-format', '15:04', '--color-scheme', vim.o.background },
      transform = function(item)
        local row = vim.json.decode(item.text)
        assert(row.version == 1 and type(row.commit) == 'string' and row.commit:match('^%x+$')
          and type(row.text) == 'string' and type(row.line) == 'string', 'Invalid lazygit commits row')
        row.cwd = cwd
        return row
      end,
    }), ctx)
  end
end

return M
