{ ... }:
{
  programs.pandoc = {
    enable = true;
    defaults = {
      citeproc = true;
      filters = [
        # Own pandoc mermaid filter (./mermaid.lua): renders `mermaid` code blocks
        # with mermaid-cli (`mmdc`) into images for the target format.
        #
        # Why write our own instead of using one of the existing filters: every
        # upstream option fails at least one of our two hard requirements, namely
        # (a) rendering the latest mermaid syntax (swimlane-beta needs mermaid >=
        # 11.16, i.e. mermaid-cli >= 11.16; nixpkgs mermaid-cli is 12.0.0) and
        # (b) a fixed default colour theme (redux-color) for all diagrams.
        # * pkgs.mermaid-filter (raghur): unmaintained since 2024-12, bundles
        #   mermaid-cli 10.6.1 (mermaid 10), so swimlane-beta dies with
        #   UnknownDiagramError; it also passes -w/-f flags that mermaid-cli 12
        #   removed. No default theme metadata.
        # * pkgs.pandoc-ext-diagram: last commit 2025-10; passes --pdfFit (removed in
        #   mermaid-cli 12), so every mermaid block fails (upstream issue #73). No
        #   default theme option either.
        # * timofurrer/pandoc-mermaid-filter: unmaintained since 2018.
        # * mxpi/pandoc-croquis (what we used before): works with mermaid-cli 12,
        #   but the theme can only be set per code block attribute, its
        #   `croquis.format` metadata covers only output format, and its default
        #   theme is `default`.
        # * gazu (Rust + WebKitGTK) though maintained is not in nixpkgs.
        # * mermaid.ink style filters upload diagram source to a third party.
        ./mermaid.lua
      ];
      # the filter puts images in pandoc's mediabag; inline them so HTML
      # output is a single self-contained file
      embed-resources = true;
      pdf-engine = "typst";
    };
  };
}
