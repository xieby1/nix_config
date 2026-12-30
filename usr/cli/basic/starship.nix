{ ... }: {
  programs.starship = {
    enable = true;
    settings = {
      directory = {
        truncation_length = 0;
        truncate_to_repo = false;
      };
      status = {
        disabled = false;
        pipestatus = true;
      };
      custom.fhs = {
        disabled = true;
        when = "test -e /nix-support/is-fhsenv";
        format = "[󱄅FHS]($style) ";
        style = "bold yellow";
      };
    };
  };
}
