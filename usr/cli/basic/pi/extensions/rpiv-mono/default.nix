{ pkgs, lib, ... }: let
  sources = import <npins> {input = ./sources.json;};
in {
  # No npm build needed: the only runtime dep is its sibling workspace package
  # (@juicesharp/rpiv-config), so drop it into node_modules by hand. Pi aliases
  # typebox / pi-tui / pi-coding-agent itself, and rpiv-i18n is an optional peer.
  #
  # ask-user.patch — unified question tool across terminal TUI and jmfederico/pi-web:
  #
  # Why we patch upstream:
  # - We want ONE question tool with ONE schema in terminal TUI and pi-web, using each
  #   host's native rich UI. Upstream registers `ask_user_question` and renders a rich
  #   tabbed pi-tui questionnaire in TUI, but in RPC hosts falls back to walking
  #   questions sequentially through ctx.ui.select()/ctx.ui.input() (rpc-fallback.ts).
  # - In jmfederico/pi-web (which binds extensions with ctx.mode === "rpc") that fallback
  #   is a poor web experience, verified in live testing:
  #     * multi-select degrades to a text input where the user types numbers ("1,3");
  #     * questions appear one dialog at a time instead of one form;
  #     * answered extension-dialog cards are browser-local and vanish on reload;
  #     * pi-web's generic tool card shows raw args/results because pi-web's native
  #       <ask-user-card> and server answer resolver ONLY recognize tool results with
  #       toolName === "ask_user" and details.ask (pi-web's askUserDomain.js); and
  #     * dialogs time out after pi-web's default 5-minute extensionDialogsTimeoutMs.
  # - Meanwhile pi-web's native `ask_user` uses a non-blocking flow (`terminate: true`
  #   + `details: { ask, interventionRequired: true }`) that ends the run, renders a
  #   persistent <ask-user-card> in chat, and delivers answers later as a follow-up
  #   `pi-web.ask.answers` message that wakes the agent. Its server/card code keys off
  #   the persisted tool name and details shape, not which code executed the tool.
  #
  # What the patch changes (confined to ask-user-question.ts, so pin bumps rebase easily):
  # - Tool name becomes `ask_user` (ASK_USER_QUESTION_TOOL_NAME; reconcile.ts already
  #   imports that constant, so active-tool reconciliation follows automatically).
  # - TUI mode is untouched: still runs rpiv's native QuestionnaireSession via
  #   ctx.ui.custom and returns answers synchronously in the same tool result.
  # - Pi Web RPC mode (detected by ctx.mode === "rpc" AND PI_WEB_DATA_DIR, so non-pi-web
  #   RPC hosts like Zed/ACP keep upstream's dialog walker) returns pi-web's native
  #   ask envelope (`terminate: true`, `details.ask`, `interventionRequired: true`):
  #     * option `value` = option label (pi-web reports `selected <value>` to the model,
  #       never label, so value must be readable text); `detail` = description/header;
  #     * optional `context` (matching pi-web's native `ask_user` schema) is passed into
  #       pi-web's top-level Markdown `context` field; when omitted, option previews are
  #       folded into it (up to 64 KiB) since pi-web's card has no side-by-side preview pane;
  #     * string lengths are clamped to pi-web's requireText limit (1000 chars) so
  #       browser submit re-validation (resolveAskUserRequest) never rejects the ask.
  #
  # Deliberate trade-off: TUI stays synchronous inside the turn; pi-web ends the turn
  # and resumes via follow-up message. In web that is a feature (survives browser
  # reloads and sessiond restarts, no 5-minute timeout, persistent Q&A history).
  #
  # REQUIRED companion setting: `PI_WEB_ASK_USER=false` in ../pi-web/default.nix.
  # Pi's tool registry applies extension tools first and session customTools last
  # (Map.set overwrites by name), so without disabling pi-web's built-in `ask_user`,
  # pi-web's customTool would shadow this extension's `ask_user` in web sessions.
  home.file.".pi/agent/extensions/rpiv-ask-user-question" = {
    source = pkgs.runCommand "rpiv-ask-user-question" { } ''
      mkdir -p $out/node_modules/@juicesharp
      cp -r ${sources.rpiv-mono}/packages/rpiv-ask-user-question/. $out/
      cp -r ${sources.rpiv-mono}/packages/rpiv-config \
        $out/node_modules/@juicesharp/rpiv-config
      # Nothing at runtime reads docs/ or the tests; their deps (vitest,
      # rpiv-test-utils) are not installed either.
      # cp keeps the store's read-only modes; patch needs write permission first.
      chmod -R u+w $out
      rm -rf $out/docs
      find $out -name '*.test.ts' -delete
      rm -f $out/test-fixtures.ts
      cd $out
      ${pkgs.patch}/bin/patch -p1 < ${./ask-user.patch}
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
