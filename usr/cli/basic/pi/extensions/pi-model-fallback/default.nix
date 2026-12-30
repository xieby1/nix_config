{ pkgs, lib, ai, ... }: let
  sources = import <npins> {input = ./sources.json;};
in {
  # config.json and state.json live in Pi's agent dir (a sibling of this
  # extension), so `/model-fallback:*` keeps writing there.
  home.file.".pi/agent/extensions/pi-model-fallback".source = pkgs.buildNpmPackage {
    name = "pi-model-fallback";
    src = sources.pi-model-fallback;
    # Pi injects @earendil-works/* and typebox at runtime; only proper-lockfile
    # is a real dependency, so the trimmed lockfile installs nothing else.
    postPatch = ''
      ${lib.getExe pkgs.jq} 'del(.devDependencies, .peerDependencies, .peerDependenciesMeta, .scripts)' package.json > package.json.tmp
      mv package.json.tmp package.json
      cp ${./package-lock.json} package-lock.json
    '';
    npmDepsHash = "sha256-8XXxcYSeq6rPOdL0BNW8lJFfM7Kco87pqNz4C6gKNaM=";
    dontNpmBuild = true;
  } + "/lib/node_modules/pi-model-fallback";

  # Merge mode preserves omitted keys and array entries. Remove stale rules
  # or statuses from the live file too; only a changed fragment triggers a merge.
  # `version` is required by validateConfigShape: without it the extension only
  # warns "config error" and stays inert.
  my.configFile.".pi/agent/model-fallback/config.json" = {
    mode = "merge";
    format = pkgs.formats.json {};
    settings = {
      version = 1;
      rules = [
        {
          name = "jw2-kimi-unavailable";
          matchProviders = [ ai.jw2-kimi.id ];
          statuses = [ 503 ];
          fallback = {
            provider = ai.jw2-minimax.id;
            model = ai.jw2-minimax.large.id;
          };
        }
        {
          name = "jw2-minimax-unavailable";
          matchProviders = [ ai.jw2-minimax.id ];
          statuses = [ 503 ];
          fallback = {
            provider = ai.minimax-cn.id;
            model = ai.minimax-cn.large.id;
          };
        }
        {
          name = "minimax-cn-unavailable";
          matchProviders = [ ai.minimax-cn.id ];
          fallback = {
            provider = ai.moonshot-cn.id;
            model = ai.moonshot-cn.large.id;
          };
        }
      ];
    };
  };
}
