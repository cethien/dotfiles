{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.programs.geary;
in {
  options.programs.geary.enable = lib.mkEnableOption "Geary mail client";

  config = lib.mkIf cfg.enable {
    home.packages = [pkgs.geary];
  };
}
