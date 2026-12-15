{
  config,
  lib,
  pkgs,
  pkgs-unstable,
  ...
}: let
  inherit (lib) mkIf mkEnableOption;
  cfg = config.programs.slack;

  autostartFile = pkgs.makeDesktopItem {
    name = "slack-autostart";
    exec = "${pkgs-unstable.slack}/bin/slack -u";
    desktopName = "Slack (Autostart)";
  };
in {
  options.programs.slack = {
    enable = mkEnableOption "slack";
    autostart = mkEnableOption "slack autostart";
  };

  config = mkIf cfg.enable {
    home.packages = [pkgs-unstable.slack];

    services.mako.settings."app-name=Slack" = {
      anchor = "top-left";
      default-timeout = 0;
      border-color = "#4a154b";
    };

    xdg.autostart.entries = lib.optionals cfg.autostart [
      "${autostartFile}/share/applications/slack-autostart.desktop"
    ];
  };
}
