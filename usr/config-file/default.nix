{ config, pkgs, lib, ... }: {
  options.my.configFile = lib.mkOption {
    type = lib.types.attrsOf (lib.types.submodule ({ config, ... }: {
      options = {
        mode = lib.mkOption {
          type = lib.types.enum [ "generate" "merge" ];
          default = "generate";
          description = ''
            Generate an immutable file, or merge a changed fragment into a writable file.
          '';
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
          type = lib.types.nullOr lib.types.lines;
          default = null;
        };
        postOnChange = lib.mkOption {
          type = lib.types.nullOr lib.types.lines;
          default = null;
        };
        yqExtraArgs = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
        };
      };
    }));
    default = {};
    description = "Structured configuration files keyed by home-relative path.";
  };

  config.assertions = lib.mapAttrsToList (path: file: {
    assertion = file.mode == "merge" || (
      file.preOnChange == null && file.postOnChange == null && file.yqExtraArgs == null
    );
    message = ''my.configFile."${path}": preOnChange, postOnChange and yqExtraArgs require mode = "merge".'';
  }) config.my.configFile;

  config.home.file = lib.mapAttrs (path: file: let
    target = "${dirOf path}/yq-merge.${baseNameOf path}";
    live = lib.escapeShellArg path;
    fragment = lib.escapeShellArg target;
  in {
    source = file.format.generate (lib.hm.strings.storeFileName path) file.settings;
  } // lib.optionalAttrs (file.mode == "merge") {
    inherit target;
    onChange = /*bash*/ ''
      ${lib.defaultTo "" file.preOnChange}
      if [[ -e ${live} ]]; then
        # *d deep-merges objects and merges arrays by index.
        run ${pkgs.yq-go}/bin/yq ea ${lib.defaultTo "" file.yqExtraArgs} -i 'select(fileIndex == 0) *d select(fileIndex == 1)' ${live} ${fragment}
      else
        cat ~/${fragment} > ~/${live}
      fi
      ${lib.defaultTo "" file.postOnChange}
    '';
  }) config.my.configFile;
}
