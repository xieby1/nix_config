{ ... }: let
  sources = import <npins> {input = ./sources.json;};
in {
  home.file.".pi/agent/extensions/pi-model-project/index.ts".source = sources.pi-model-project + "/index.ts";
}
