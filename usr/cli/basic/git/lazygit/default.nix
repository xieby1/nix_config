{ config, ... }: {
  imports = [ ./co-author ./center-head ];
  cachix_packages = [ config.programs.lazygit.package ];
  programs.lazygit = {
    enable = true;
    settings = {
      gui = {
        # Keep one unified file list instead of the 0.69 default split into staged and unstaged sections.
        separateStagedAndUnstagedFiles = false;
        # screenMode = "half";
        mainPanelSplitMode = "horizontal";
        expandFocusedSidePanel = true;
        expandedSidePanelWeight = 4;
        commitAuthorLongLength = builtins.stringLength "xieby1";

        # https://pkg.go.dev/time#Time.Format
        # Year: "2006" "06"
        # Month: "Jan" "January" "01" "1"
        # Day of the week: "Mon" "Monday"
        # Day of the month: "2" "_2" "02"
        # Day of the year: "__2" "002"
        # Hour: "15" "3" "03" (PM or AM)
        # Minute: "4" "04"
        # Second: "5" "05"
        # AM/PM mark: "PM"
        timeFormat = "2006.01.02";
        shortTimeFormat = "15:04";
      };
      keybinding = {
        universal = {
          rangeSelectDown = "";
          rangeSelectUp = "";
          prevPage = "<pgup>";
          nextPage = "<pgdown>";
          scrollUpMain = [ "<s-up>" ];
          scrollDownMain = [ "<s-down>" ];
        };
      };
      promptToReturnFromSubprocess = false;
      git = {
        # Use git's diff with +/- signs instead of the 0.69 default builtin renderer (colored backgrounds).
        diffRenderers = [ { type = "rawGit"; } ];
        autoFetch = false;
        ignoreWhitespaceInDiffView = true;
      };
    };
  };
}
