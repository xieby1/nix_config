{ config, pkgs, lib, ... }: let
  sources = import <npins> {input = ./sources.json;};
in {
  home.file.".pi/agent/extensions/pi-language-tutor".source = pkgs.buildNpmPackage {
    name = "pi-language-tutor";
    src = sources.pi-language-tutor;
    patches = [
      ./report-review-events.patch
      ./learn-error-notify.patch
      ./pi-web-review.patch
    ];
    postPatch = ''
      substituteInPlace src/config.ts src/flashcards.ts src/flashcard-settings.ts \
        --replace-fail "'.pi', 'agent'," "'.pi', 'agent', 'pi-language-tutor',"
      substituteInPlace src/config.ts README.md README.zh-CN.md \
        --replace-fail '~/.pi/agent/language-learn.json' '~/.pi/agent/pi-language-tutor/language-learn.json'
      substituteInPlace README.md README.zh-CN.md \
        --replace-fail '~/.pi/agent/flashcards.json' '~/.pi/agent/pi-language-tutor/flashcards.json' \
        --replace-fail '~/.pi/agent/flashcards-settings.json' '~/.pi/agent/pi-language-tutor/flashcards-settings.json'
      ${lib.getExe pkgs.jq} 'del(.peerDependencies, .devDependencies, .scripts)' package.json > package.json.tmp
      mv package.json.tmp package.json
      cp ${./package-lock.json} package-lock.json
    '';
    npmDepsHash = "sha256-B/zm5R+69hvwMYLkfUGMn0oVcXkO7lVKW/wAA+YZEdQ=";
    dontNpmBuild = true;
    npmRebuildFlags = [ "--ignore-scripts" ];
    postInstall = ''
      patch -p1 -d "$out/lib/node_modules/pi-language-tutor/node_modules/glimpseui" < ${./glimpse-stderr.patch}
    '';
  } + /lib/node_modules/pi-language-tutor;

  # Render `lang-review` custom messages as distinct cards in pi-web.
  home.file.".local/state/pi-web/plugins/languagetutor.card".source = ./pi-web-card;

  # Atomic writes replace file symlinks; link the writable directory instead.
  home.file.".pi/agent/pi-language-tutor".source = config.lib.file.mkOutOfStoreSymlink ~/Gist/Data/pi/pi-language-tutor;
  my.syncthing.Gist-stignore = lib.mkAfter [
    "/Data/pi/pi-language-tutor/*.tmp"
  ];
}
