{ enableExtendedCLI }: # local-args
# My feeling: configure javascript/typescript plugins is awful.
{ config, lib, ... }: {
  imports = [
    ./pi-hermes-memory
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
  home.file.".pi/agent/extensions/titlebar-spinner.ts".source = config.my.pi.finalPackage.src
    + "/packages/coding-agent/examples/extensions/titlebar-spinner.ts";
}
