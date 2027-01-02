{
  config,
  lib,
  pkgs,
  pkgs-unstable,
  ...
}: let
  inherit (lib) mkIf mkEnableOption optionals;
  cfg = config.programs.ardour;

  # Ardour links against libjack2, so keep the original package (assets,
  # desktop entry, bundled libs) and only wrap its main binary for PipeWire JACK.
  ardourWrapped = pkgs.symlinkJoin {
    name = "ardour-pipewire";
    paths = [pkgs-unstable.ardour];
    nativeBuildInputs = [pkgs.makeWrapper];
    postBuild = ''
      wrapProgram "$out/bin/${pkgs-unstable.ardour.meta.mainProgram}" \
        --prefix LD_LIBRARY_PATH : ${pkgs.pipewire.jack}/lib
    '';
  };
in {
  options.programs.ardour.enable = mkEnableOption "enable ardour";

  config = mkIf cfg.enable {
    home.packages = [ardourWrapped];

    wayland.windowManager.hyprland.extraLuaFiles = {
      "99-ardour" =
        # lua
        ''
          hl.window_rule({
              match = {
                  class = "^(Ardour)$",
              },
              workspace = hl.defaultWorkspace.daw,
          		center = false,
          })
        '';
    };
  };
}
