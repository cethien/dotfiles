{
  config,
  lib,
  pkgs,
  pkgs-unstable,
  ...
}: let
  inherit (lib) mkIf mkEnableOption optionals;
  cfg = config.programs;
  dawEnabled = config.programs.renoise.enable || config.programs.ardour.enable;
in {
  config = {
    home.packages = mkIf dawEnabled (with pkgs-unstable; [
      vital
    ]);
  };
}
