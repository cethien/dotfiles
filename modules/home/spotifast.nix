{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkEnableOption mkIf mkPackageOption;
  cfg = config.programs.spotifast;
  spotifast = lib.getExe cfg.package;
in {
  options.programs.spotifast = {
    enable = mkEnableOption "Spotifast, a native Spotify client and remote controller";

    package = mkPackageOption pkgs "spotifast" {};
  };

  config = mkIf cfg.enable {
    home.packages = [cfg.package];

    wayland.windowManager.hyprland.extraLuaFiles."99-spotifast" =
      #lua
      ''
        hl.bind("SUPER + M", hl.dsp.exec_cmd("${spotifast}"))
        hl.bind("XF86Music", hl.dsp.exec_cmd("${spotifast}"))

        if hl.defaultWorkspace.spotify then
          hl.window_rule({
            match = { class = "^(spotifast)$", },
            workspace = hl.defaultWorkspace.spotify,
          })
        end
      '';
  };
}
