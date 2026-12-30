{ iconCatalogs, ... }: {
  my.nvim.snacks.setupArgs.picker.sources.icons.custom_sources.latex =
    iconCatalogs.julia-latex-symbols-json;
  my.nvim.snacks.extraLuaConfig = /*lua*/ ''
    do
      -- Keep the built-in parsers: custom_sources expects a different JSON format.
      local sources = require("snacks.picker.source.icons").sources
      sources.nerd_fonts.url = "${iconCatalogs.nerd-fonts-glyphs}"
      sources.emoji.url = "${iconCatalogs.unicode-emoji}"

      vim.keymap.set({'n', 'i'}, '<a-i>', function() Snacks.picker.icons({
        layout = { preset = "select" },
        transform = function(item)
          item.text = item.icon .. " " .. item.text
        end,
      }) end)
    end
  '';
}
