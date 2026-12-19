-- mermaid.lua – pandoc filter rendering `mermaid` code blocks with
-- mermaid-cli (`mmdc`). See default.nix for why we own this filter.
--
-- Theme is fixed to redux-color; a broken diagram warns and is left as code.

local MIME = { svg = 'image/svg+xml', pdf = 'application/pdf', png = 'image/png' }

-- The image type follows the output format: SVG for HTML-ish output, PDF for
-- LaTeX-family targets (mmdc embeds nothing in PDF), PNG for office formats
-- that handle SVG poorly.
local function image_extension(format)
  if format == 'html' or format == 'html4' or format == 'html5'
    or format == 'revealjs' or format == 'chunkedhtml'
    or format == 'epub' or format == 'epub3' or format == 's5'
    or format == 'slidy' or format == 'slideous' or format == 'dzslides' then
    return 'svg'
  elseif format == 'latex' or format == 'beamer' or format == 'context'
    or format == 'typst' or format == 'ms' or format == 'pdf' then
    return 'pdf'
  end
  return 'png'
end

function CodeBlock(cb)
  if not cb.classes:includes('mermaid') then
    return nil
  end
  local ext = image_extension(FORMAT)
  local ok, img = pcall(pandoc.pipe, 'mmdc', {
    '-e', ext,
    '-t', 'redux-color',
    '-i', '-', '-o', '-',
  }, cb.text)
  if not ok then
    -- Leave the code block in place and warn instead of killing the whole
    -- document for one bad diagram.
    warn('mermaid.lua: ' .. tostring(img))
    return nil
  end
  local name = pandoc.sha1(img) .. '.' .. ext
  pandoc.mediabag.insert(name, MIME[ext], img)
  return pandoc.Para{pandoc.Image({}, name)}
end
