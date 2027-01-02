{
  config,
  lib,
  pkgs,
  pkgs-unstable,
  ...
}: let
  inherit (lib) mkIf mkEnableOption optionals;
  cfg = config.programs.renoise;

  renoiseWrapped = pkgs.writeShellScriptBin "renoise" ''
    export VST3_PATH="$HOME/.nix-profile/lib/vst3:/run/current-system/sw/lib/vst3"
    exec ${pkgs.pipewire.jack}/bin/pw-jack ${pkgs-unstable.renoise}/bin/renoise "$@"
  '';
in {
  options.programs.renoise.enable = mkEnableOption "enable renoise";

  config = mkIf cfg.enable {
    home.packages = [renoiseWrapped];

    xdg.desktopEntries.renoise = {
      name = "Renoise";
      genericName = "Music Sequencer";
      exec = "renoise %F";
      icon = "renoise";
      type = "Application";
      categories = ["AudioVideo" "Audio"];
      mimeType = ["application/x-renoise-song" "application/x-renoise-instrument"];
    };

    wayland.windowManager.hyprland.extraLuaFiles = {
      "99-renoise" =
        # lua
        ''
          hl.window_rule({
              match = {
                  class = "^(Renoise)$",
              },
              workspace = hl.defaultWorkspace.daw,
              center = false,
          })

          hl.window_rule({
              match = {
                  class = "^(Renoise)$",
                  title = "^(Vital|.*Plugin.*)",
              },
              float = true,
              center = true,
          })
        '';
    };
  };
}
