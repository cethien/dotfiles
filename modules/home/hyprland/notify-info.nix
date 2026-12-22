{
  lib,
  config,
  pkgs,
  ...
}: {
  config = {
    wayland.windowManager.hyprland.extraLuaFiles = {
      "99-notify-info" = let
        pkg = pkgs.writeShellScriptBin "notify-info" ''
          export PATH="${lib.makeBinPath [config.services.network-status.package pkgs.jq pkgs.libnotify pkgs.procps pkgs.gawk pkgs.coreutils pkgs.iproute2 pkgs.iputils]}:$PATH"
          ${builtins.readFile ./notify-info.sh}
        '';
        notify-info = "${pkg}/bin/notify-info";
      in
        # lua
        ''
          hl.bind("SUPER + I", hl.dsp.exec_cmd("${notify-info}"))
        '';
    };
  };
}
