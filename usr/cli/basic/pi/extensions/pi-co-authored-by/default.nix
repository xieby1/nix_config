{ pkgs, ... }: let
  sources = import <npins> {input = ./sources.json;};
in {
  home.file.".pi/agent/extensions/pi-co-authored-by".source = pkgs.applyPatches {
    name = "pi-co-authored-by";
    src = sources.shelken-pi-extensions.outPath + "/extensions/pi-co-authored-by";
    # A root entrypoint makes Pi's compact banner show pi-co-authored-by, not src.
    postPatch = ''
      ${pkgs.jq}/bin/jq '.pi.extensions = ["./index.ts"]' package.json > package.json.new
      mv package.json.new package.json
      echo 'export { default } from "./src/index.ts";' > index.ts
      substituteInPlace src/index.ts --replace-fail \
        'const modelName = model ? (model.name || `''${model.provider}/''${model.id}`) : "unknown";' \
        'const modelName = (model ? (model.name || `''${model.provider}/''${model.id}`) : "unknown") + (ctx.thinkingLevel ? ` (''${ctx.thinkingLevel})` : "");'
    '';
  };
}
