{
  config,
  lib,
  pkgs-unstable,
  ...
}: let
  inherit (lib) mkEnableOption mkIf;
  cfg = config.programs.dolphin-emu;
in {
  options.programs.dolphin-emu.enable = mkEnableOption "dolphin-emu";

  config = mkIf cfg.enable {
    home.packages = [pkgs-unstable.dolphin-emu];

    wayland.windowManager.hyprland.extraLuaFiles = {
      "99-dolphin" =
        # lua
        ''
          hl.window_rule({
              match = {
                  class = "^(dolphin-emu)$",
              },
              center = false,
          })

          hl.window_rule({
              match = {
                  class = "^(dolphin-emu)$",
                  title = "^Dolphin .* \\| .*",
              },
              workspace = hl.defaultWorkspace.gaming,
              center = false,
          })
        '';
    };
  };
}
