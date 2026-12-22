{
  lib,
  config,
  pkgs,
  ...
}: let
  inherit (lib) mkEnableOption mkIf mkOption types;
  cfg = config.services.network-status;
  inherit (config.lib.deeznuts) mkArgcBashBin;

  network-status-unwrapped = mkArgcBashBin {
    src = ./network-status.sh;
    extraRuntimeDeps = with pkgs; [
      iproute2
      iputils
      getent
      jq
    ];
  };

  network-status = pkgs.symlinkJoin {
    name = "network-status";
    paths = [network-status-unwrapped];
    nativeBuildInputs = [pkgs.makeWrapper];
    postBuild = ''
      wrapProgram $out/bin/network-status \
        --set NETWORK_STATUS_LAN_DEGRADED_CHECK "${
        if cfg.enableLanDegradedCheck
        then "1"
        else "0"
      }"
    '';
  };

  cmd = "${network-status}/bin/network-status";
in {
  options.services.network-status = {
    enable = mkEnableOption "central network status checker";

    package = mkOption {
      type = types.package;
      readOnly = true;
      default = network-status;
      description = "The network-status package.";
    };

    command = mkOption {
      type = types.str;
      readOnly = true;
      default = cmd;
      description = "Path to the network-status command.";
    };

    enableLanDegradedCheck = mkOption {
      type = types.bool;
      default = false;
      description = "Enable gateway/LAN degraded checks (for hosts where local gateway issues matter).";
    };

    intervalSec = mkOption {
      type = types.ints.positive;
      default = 20;
      description = "Refresh interval for the cached network status.";
    };
  };

  config = mkIf cfg.enable {
    home.packages = [network-status];

    home.sessionVariables = {
      NETWORK_STATUS_LAN_DEGRADED_CHECK =
        if cfg.enableLanDegradedCheck
        then "1"
        else "0";
    };
  };
}
