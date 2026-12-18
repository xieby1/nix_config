local api, ts = vim.api, vim.treesitter
local ns = api.nvim_create_namespace('CommentsAs')
local mode = 'markdown'
local cache = {}

-- Query only comments rather than running every host highlight rule on each edit.
local queries = {}
local function comment_query(lang)
  if queries[lang] ~= nil then return queries[lang] end
  local symbols = ts.language.inspect(lang).symbols
  local nodes = {}
  for _, name in ipairs({ 'comment', 'line_comment', 'one_line_comment', 'block_comment' }) do
    if symbols[name] then nodes[#nodes + 1] = '(' .. name .. ')' end
  end
  queries[lang] = #nodes > 0 and ts.query.parse(lang, '[' .. table.concat(nodes, ' ') .. '] @comment')
  return queries[lang]
end

-- Return the opening and closing delimiters, including doc-comment markers.
local function delimiters(text, commentstring)
  local open = text:match('^%-%-%[(=*)%[')
  if open then return '--[' .. open .. '[', ']' .. open .. ']' end
  if vim.startswith(text, '/*') then
    return text:match('^(/%*[*!])') or '/*', '*/'
  end
  if vim.startswith(text, '<!--') then return '<!--', '-->' end
  open = text:match('^(//[/!])') or text:match('^(//)')
  if open then return open, '' end
  local prefix, suffix = commentstring:match('^(.-)%s*%%s%s*(.-)$')
  if prefix and prefix ~= '' and vim.startswith(text, prefix) then return prefix, suffix end
end

-- Parse clean comment text so line prefixes never become markup or receive its highlights.
local function highlights(text)
  local parser = ts.get_string_parser(text, mode)
  local spans = {}
  parser:parse(true)
  parser:for_each_tree(function(tree, langtree)
    local lang = langtree:lang()
    local query = ts.query.get(lang, 'highlights')
    if not query then return end
    for id, node, meta in query:iter_captures(tree:root(), text) do
      local name = query.captures[id]
      if not vim.startswith(name, '_') and name ~= 'spell' and name ~= 'nospell' then
        local sr, sc, _, er, ec = unpack(ts.get_range(node, text, meta[id]))
        -- Keep relative query priorities, above host comment colors but below diagnostics.
        local priority = tonumber((meta[id] or {}).priority or meta.priority) or vim.hl.priorities.treesitter
        spans[#spans + 1] = { sr, sc, er, ec, '@' .. name .. '.' .. lang,
          math.min(priority + 40, vim.hl.priorities.diagnostics - 1) }
      end
    end
  end)
  return spans
end

local function refresh(buf)
  if mode == 'off' or not api.nvim_buf_is_loaded(buf) then return end
  local tick, ft = api.nvim_buf_get_changedtick(buf), vim.bo[buf].filetype
  local cs = vim.bo[buf].commentstring
  local old = cache[buf] or {}
  if old.tick == tick and old.ft == ft and old.cs == cs then return end
  api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  local parser = ts.get_parser(buf)
  local query = parser and comment_query(parser:lang())
  if not query then return end
  local snippets = {}
  local lines, offsets, start = {}, {}, 0
  local function flush()
    if #lines == 0 then return end
    local text = table.concat(lines, '\n')
    local spans = snippets[text] or (old.snippets or {})[text] or highlights(text)
    snippets[text] = spans
    for _, s in ipairs(spans) do
      for row = s[1], math.min(s[3], #lines - 1) do
        local left = row == s[1] and s[2] or 0
        local right = row == s[3] and s[4] or #lines[row + 1]
        if left < right then
          local col = offsets[row + 1]
          api.nvim_buf_set_extmark(buf, ns, start + row, col + left, {
            end_col = col + right, hl_group = s[5], priority = s[6],
          })
        end
      end
    end
    lines, offsets = {}, {}
  end

  local last_end = -1
  for _, node in query:iter_captures(parser:parse()[1]:root(), buf) do
    local row, col, byte = node:start()
    if byte >= last_end then -- Don't repeat nested comments.
      local text = ts.get_node_text(node, buf):gsub('\n$', '')
      local open, close = delimiters(text, cs)
      if open then
        last_end = select(3, node:end_())
        local standalone = close ~= '' or (col > 0 and api.nvim_buf_get_text(buf, row, 0, row, col, {})[1]:find('%S'))
        if standalone or row ~= start + #lines then flush() end
        if #lines == 0 then start = row end
        local finish = close ~= '' and vim.endswith(text, close) and #text - #close or #text
        local body = text:sub(#open + 1, finish)
        local space = body:sub(1, 1) == ' ' and 1 or 0
        for i, line in ipairs(vim.split(body:sub(space + 1), '\n', { plain = true })) do
          local prefix = i == 1 and col + #open + space or 0
          if i > 1 and (open == '/**' or open == '/*!') then
            local leader = line:match('^%s*%* ?') or ''
            prefix, line = #leader, line:sub(#leader + 1)
          end
          lines[#lines + 1], offsets[#offsets + 1] = line, prefix
        end
        if standalone then flush() end
      end
    end
  end
  flush()
  cache[buf] = { tick = tick, ft = ft, cs = cs, snippets = snippets }
end

api.nvim_create_autocmd({ 'BufWinEnter', 'FileType', 'TextChanged', 'CursorHoldI', 'InsertLeave' }, {
  callback = function(ev) refresh(ev.buf) end,
})
api.nvim_create_autocmd('BufWipeout', { callback = function(ev) cache[ev.buf] = nil end })

local modes = { 'markdown', 'typst', 'off' }
api.nvim_create_user_command('CommentsAs', function(cmd)
  if cmd.args == '' then print(mode); return end
  if not vim.tbl_contains(modes, cmd.args) then error('Expected markdown, typst, or off') end
  if mode == cmd.args then return end
  if cmd.args ~= 'off' then assert(ts.language.add(cmd.args)) end
  mode = cmd.args
  cache = {}
  for _, buf in ipairs(api.nvim_list_bufs()) do
    if api.nvim_buf_is_loaded(buf) then
      if mode == 'off' then api.nvim_buf_clear_namespace(buf, ns, 0, -1) else refresh(buf) end
    end
  end
end, {
  nargs = '?', desc = 'Show or set comment highlighting for this Neovim instance',
  complete = function(prefix)
    return vim.tbl_filter(function(m) return vim.startswith(m, prefix) end, modes)
  end,
})
