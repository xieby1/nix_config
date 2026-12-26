{ ... }: let
  sources = import <npins> {input = ./sources.json;};
in {
  home.file.".pi/agent/extensions/pi-heuristic-notify.ts".source = sources.pi-heuristic-notify.outPath + "/src/index.ts";
}
