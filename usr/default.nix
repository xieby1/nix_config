#MC # usr/default.nix
#MC
#MC home-manager的入口配置文件，它导入了：
#MC
#MC * [`./usr/cli`](./usr/cli/default.nix.md)：我的所有CLI程序的配置
#MC * [`./usr/gui`](./usr/gui/default.nix.md)：我的所有GUI程序的配置
#MC
#MC 因为部分系统不需要GUI程序，比如安卓手机nix-on-droid或是树莓派等。
#MC 我利用环境变量`DISPLAY`用于判断是否导入GUI程序的配置。
{
  enableGraphics ? true,
  enableExtendedCLI ? true,
  enableServer ? false,
}: # local args
{ lib, ... }: {
  imports = [
    ./ai
    ./cachix-push.nix
    ./config-file
    ./syncthing-gist-ignore.nix
    (lib.modules.importApply ./cli { inherit enableExtendedCLI enableServer; })
  ]
  ++ lib.optional enableGraphics ./gui;
  _module.args = {
    iconCatalogs = let pins = import <npins> { input = ./sources.json; }; in {
      nerd-fonts-glyphs = pins.nerd-fonts-glyphs.outPath;
      unicode-emoji = pins.unicode-emoji.outPath;
      # Snacks requires JSON; Julia escapes TeX's leading backslash in its source.
      julia-latex-symbols-json = let
        parse = line: let match = builtins.match "^ *\"(\\\\\\\\[^\"]+)\" *=> *\"([^\"\\\\]+)\",.*$" line; in
          if match == null then [] else [{
            name = lib.removePrefix "\\" (builtins.elemAt match 0);
            icon = builtins.elemAt match 1;
            category = "Symbols";
          }];
      in builtins.toFile "julia-latex-symbols.json" (builtins.toJSON
        (lib.unique (lib.concatMap parse (lib.splitString "\n" (builtins.readFile pins.julia-latex-symbols.outPath)))));
    };
    isNixOnDroid = (builtins.getEnv "USER") == "nix-on-droid";
  };
}
