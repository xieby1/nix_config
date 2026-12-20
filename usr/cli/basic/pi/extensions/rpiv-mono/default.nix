{ pkgs, lib, ... }: let
  sources = import <npins> {input = ./sources.json;};
in {
  # No npm build needed: the only runtime dep is its sibling workspace package
  # (@juicesharp/rpiv-config), so drop it into node_modules by hand. Pi aliases
  # typebox / pi-tui / pi-coding-agent itself, and rpiv-i18n is an optional peer.
  home.file.".pi/agent/extensions/rpiv-ask-user-question" = {
    source = pkgs.runCommand "rpiv-ask-user-question" { } ''
      mkdir -p $out/node_modules/@juicesharp
      cp -r ${sources.rpiv-mono}/packages/rpiv-ask-user-question/. $out/
      cp -r ${sources.rpiv-mono}/packages/rpiv-config \
        $out/node_modules/@juicesharp/rpiv-config
      # Nothing at runtime reads docs/ or the tests; their deps (vitest,
      # rpiv-test-utils) are not installed either.
      # cp keeps the store's read-only modes.
      chmod -R u+w $out
      rm -rf $out/docs
      find $out -name '*.test.ts' -delete
      rm -f $out/test-fixtures.ts
    '';
  };

  home.file.".pi/agent/extensions/rpiv-todo" = {
    source = pkgs.buildNpmPackage {
      name = "rpiv-todo";
      src = sources.rpiv-mono;
      # Trim monorepo to only rpiv-todo's workspace deps so npm fetches less.
      # Strip devDeps from root and peerDeps from workspace packages — Pi
      # provides @earendil-works/* at runtime.
      postPatch = ''
        ${lib.getExe pkgs.jq} '
          .workspaces = ["packages/rpiv-todo", "packages/rpiv-config", "packages/rpiv-i18n"]
          | .devDependencies = {}
          | .scripts = {}
        ' package.json > package.json.tmp && mv package.json.tmp package.json
        for p in packages/rpiv-{todo,config,i18n}; do
          ${lib.getExe pkgs.jq} 'del(.peerDependencies, .devDependencies)' \
            "$p/package.json" > "$p/package.json.tmp" && mv "$p/package.json.tmp" "$p/package.json"
        done
        cp ${./lockfile.json} package-lock.json
      '';
      npmDepsHash = "sha256-QmawBpJVX4jyQ4vLZOyIlo1iCUzEYNrBlOqgOMCHG5Q=";
      dontNpmBuild = true;
    } + /lib/node_modules/rpiv-mono/packages/rpiv-todo;
  };
}
