{ pkgs, lib, ai, ... }: let
  sources = import <npins> {input = ./sources.json;};
in {
  home.file.".pi/agent/extensions/pi-title".source = pkgs.buildNpmPackage {
    name = "pi-title";
    src = sources.pi-title + "/extensions/title";
    postPatch = ''
      ${lib.getExe pkgs.jq} 'del(.peerDependencies, .devDependencies, .scripts)' package.json > package.json.tmp
      mv package.json.tmp package.json
      cp ${./package-lock.json} package-lock.json
    '';
    npmDepsHash = "sha256-r4w9nnnKSZzYnvZ0mAiZt2XSx4uqFixiMJsJDGqhr7o=";
    dontNpmBuild = true;
  } + "/lib/node_modules/pi-title";

  yq-merge.".pi/agent/pi-title.jsonc" = {
    generator = builtins.toJSON;
    expr = {
      refreshTurns = 5;
      model = let
        effort = lib.findFirst (option: option.type == "effort")
          (throw "pi-title model has no reasoning effort levels") ai.default_small.model.reasoning_options;
      in "${ai.default_small.provider.id}/${ai.default_small.model.id}:${lib.head effort.values}";
    };
  };
}
