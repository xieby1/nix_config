# Noctalia's /emo launcher reads a single bundled emoji.json.
# Extend it with the same pinned emoji and Nerd Font catalogs as Snacks,
# keeping Noctalia's original emoji order, categories, and search keywords.
{ iconCatalogs, ... }: {
  nixpkgs.overlays = [
    (final: prev: {
      noctalia = prev.noctalia.overrideAttrs (old: {
        patches = (old.patches or []) ++ [ ./fuzzy-search.patch ];
      });
      noctalia-wrapped = prev.noctalia-wrapped.overrideAttrs (old: {
        nativeBuildInputs = (old.nativeBuildInputs or []) ++ [ final.makeWrapper ];
        # symlinkJoin has already folded postBuild into buildCommand at this point.
        buildCommand = old.buildCommand + ''
          assets="$out/share/noctalia/assets"
          ${final.python3}/bin/python ${./merge.py} "$assets/emoji.json" \
            ${iconCatalogs.unicode-emoji} ${iconCatalogs.nerd-fonts-glyphs} \
            ${iconCatalogs.julia-latex-symbols-json} \
            > "$assets/emoji.json.new"
          mv -f "$assets/emoji.json.new" "$assets/emoji.json"

          # Noctalia resolves /proc/self/exe, not the symlink used to launch it.
          rm "$out/bin/noctalia"
          makeWrapper ${final.noctalia}/bin/noctalia "$out/bin/noctalia" \
            --set NOCTALIA_APP_ASSETS_DIR "$assets"
        '';
      });
    })
  ];

  xdg.desktopEntries.noctalia-emo = {
    name = "Noctalia Emo (icons, glyphs, symbols, characters)";
    exec = ''noctalia msg panel-open launcher "/emo "'';
    icon = "noctalia";
  };
}
