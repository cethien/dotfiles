{
  pkgs,
  lib,
  config,
  ...
}: let
  inherit (config.lib.deeznuts) mkArgcBashBin;
  cfg = config.programs.utils;

  update = mkArgcBashBin {
    src = ./update.sh;
    extraRuntimeDeps = with pkgs; [nvd hostname-debian];
  };
  execUpdate = "${update}/bin/update";
in {
  options.programs.utils.enable = lib.mkEnableOption "utils";

  config = lib.mkIf cfg.enable {
    home.packages = with pkgs; [
      update
      (mkArgcBashBin {
        src = ./init.sh;
        extraRuntimeDeps = with pkgs; [nix git tmux direnv];
      })
      (writeShellScriptBin "cleanup" (builtins.readFile ./cleanup.sh))
      (writeShellScriptBin "clip" (builtins.readFile ./clip.sh))
      (writeShellScriptBin "uln" (builtins.readFile ./uln.sh))
    ];

    xdg.desktopEntries = {
      system-update = {
        name = "System Update";
        comment = "Update NixOS or system packages";
        exec = "sudo ${execUpdate}";
        terminal = true;
        icon = "system-software-update";
        categories = ["System" "Settings"];
      };
    };

    programs.tmux.keybindings = [
      {
        key = "u";
        action = "new-window -an update sudo ${execUpdate}";
      }
    ];
  };
}
