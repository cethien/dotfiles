{
  lib,
  config,
  ...
}: let
  inherit (config.lib.deeznuts) mkArgcBashBin';
  cfg = config.programs.newnote;

  newnote = mkArgcBashBin' ./newnote.sh;
  execNewnote = "${newnote}/bin/newnote";
in {
  options.programs.newnote.enable = lib.mkEnableOption "newnote";

  config = lib.mkIf cfg.enable {
    home.packages = [newnote];

    xdg.desktopEntries.create-note = {
      name = "newnote";
      exec = execNewnote;
      terminal = true;
      icon = "text-editor";
      categories = ["Utility"];
    };

    programs.tmux.keybindings = [
      {
        key = "n";
        action = "new-window -an newnote ${execNewnote}";
      }
    ];

    programs.yazi.keymap.mgr.prepend_keymap = [
      {
        on = ["g" "n"];
        run = "cd ~/notes";
        desc = "goto notes";
      }
    ];

    services.syncthing.settings = lib.mkIf config.services.syncthing.enable {
      folders.notes = {
        id = "notes";
        path = "${config.home.homeDirectory}/notes";
        devices = ["hp-430-g7" "xiaomi-15" "tower-of-power"];
      };
    };
  };
}
