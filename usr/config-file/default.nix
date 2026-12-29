{ config, pkgs, lib, ... }: {
  options.my.configFile = lib.mkOption {
    type = lib.types.attrsOf (lib.types.submodule ({ config, ... }: {
      options = {
        mode = lib.mkOption {
          type = lib.types.enum [ "merge" ];
          description = "Merge the generated settings into a writable file when the fragment changes.";
        };
        format = lib.mkOption {
          type = lib.types.raw;
          description = "A pkgs.formats value, defined once per file.";
        };
        settings = lib.mkOption {
          type = config.format.type;
          default = {};
          description = "Settings contributed by modules and serialized by the file's format.";
        };
        preOnChange = lib.mkOption {
          type = lib.types.lines;
          default = "";
        };
        postOnChange = lib.mkOption {
          type = lib.types.lines;
          default = "";
        };
        yqExtraArgs = lib.mkOption {
          type = lib.types.str;
          default = "";
        };
      };
    }));
    default = {};
    description = "Structured configuration files keyed by home-relative path.";
  };

  config.home.file = lib.mapAttrs (path: file: lib.mkIf (file.mode == "merge") (let
    target = "${dirOf path}/yq-merge.${baseNameOf path}";
    live = lib.escapeShellArg path;
    fragment = lib.escapeShellArg target;
  in {
    inherit target;
    source = file.format.generate (lib.hm.strings.storeFileName path) file.settings;
    onChange = /*bash*/ ''
      ${file.preOnChange}
      if [[ -e ${live} ]]; then
        # *d deep-merges objects and merges arrays by index.
        run ${pkgs.yq-go}/bin/yq ea ${file.yqExtraArgs} -i 'select(fileIndex == 0) *d select(fileIndex == 1)' ${live} ${fragment}
      else
        cat ~/${fragment} > ~/${live}
      fi
      ${file.postOnChange}
    '';
  })) config.my.configFile;
}
