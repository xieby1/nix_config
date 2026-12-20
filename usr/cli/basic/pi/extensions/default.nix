{ enableExtendedCLI, pipkgs }: # local-args
# My feeling: configure javascript/typescript plugins is awful.
{ lib, ... }: {
  imports = [
    (lib.modules.importApply ./pi-hermes-memory { inherit pipkgs; })
    ./pi-co-authored-by
    ./pi-math
    ./pi-language-tutor
    # No pi-retry: its detached loop can check before the retry starts, resetting backoff and bypassing limits.
    # Pi's native retry owns the lifecycle; we don't need the extension's continuation or nudge features.
    ./pi-context-view
    ./pi-model-fallback
    ./pi-model-project
    ./pi-skill-usage
    ./heuristic-notify
    ./pi-web-access
    ./pi-title
    ./pi-subagents
    ./ponytail
    ./rpiv-mono
  ] ++ lib.optionals enableExtendedCLI [
    ./pi-read-aloud
  ];
  home.file = {
    # - Plan Extensions Comparison:
    #   - qmx/pi-plan-mode: fully read-only thus does not write md.
    #   - backnotprop/plannotator: I don't need the web annotation UI.
    #   - burneikis/pi-plan: no read-only support.
    # pi-constell-plan is a pi extension published by tridha643 from a fork that adds a packages/pi-constell directory to Owen
    # Gretzinger's original Constellagent desktop app, but its npm metadata incorrectly links to the upstream
    # owengretzinger/constellagent repo—which lacks that code—instead of the fork where the extension actually lives.
    #
    # OpenCode vs pi-constell-plan:
    # I test OpenCode plan mode and pi-constell-plan: using the prompt:
    # > Explain the essay "Memory dependence prediction using store sets" for me. You should first fetch it from internet, probably a
    # > pdf, then process pdf, then work on the content let me know what this paper it talk about.
    # OpenCode completely ignores plan mode, it call subagent to fetch pdf from the web, call subagent to explore, ...
    # pi-constell-plan obey perfectly: it write a plan file, then start follow the plan file.
    # Compared with upstream pi examples/extensions/plan-mode:
    # - upstream example: read-only planning + in-session todo execution tracking with [DONE:n] markers.
    # - pi-constell-plan: clarification-gated plan-file export to ~/.pi-constell/plans/, Constellagent-compatible, no todo executor.
    # - pi-constell-plan keeps write/edit available only for the active plan file after askUserQuestion; upstream disables write/edit entirely.
    # - pi-constell-plan does not allow DDGS MCP.
    # - builtin plan-mode also has `/todos`, which is the same name as rpiv-todo

    ".pi/agent/extensions/titlebar-spinner.ts" = {
      source = pipkgs.pi-coding-agent.src
        + "/packages/coding-agent/examples/extensions/titlebar-spinner.ts";
    };
  };
}
