{
  lib,
  config,
  pkgs,
  ...
}: let
  inherit (config.lib.deeznuts) mkArgcBashBin;
  cfg = config.programs.fmtusb;

  fmtusb = mkArgcBashBin {
    src = ./fmtusb.sh;
    extraRuntimeDeps = with pkgs; [
      util-linux
      udisks2
      e2fsprogs
      dosfstools
      exfatprogs
      btrfs-progs
      ntfs3g
    ];
  };
in {
  options.programs.fmtusb.enable = lib.mkEnableOption "interactive USB formatting tool";

  config = lib.mkIf cfg.enable {
    home.packages = [fmtusb];
  };
}
