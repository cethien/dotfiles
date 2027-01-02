{
  lib,
  config,
  pkgs,
  ...
}: let
  cfg = config.programs.utils-net;
  inherit (config.lib.deeznuts) mkArgcBashBin;

  sitecheck = mkArgcBashBin {
    src = ./sitecheck.sh;
    extraRuntimeDeps = with pkgs; [
      tmux
      jq
      whois
      openssl
      doggo
      curl
      nmap
      cariddi
      dalfox
      dirsearch
      sqlmap
      util-linux # script(1): pty for pane commands, keeps colors/progress intact
      trippy # fallback for the /run/wrappers/bin/trip wrapper
    ];
  };

  bandwidth = pkgs.writeShellScriptBin "bandwidth" ''
    export PATH="${pkgs.lib.makeBinPath (with pkgs; [
      iperf3
      gum
      coreutils
    ])}:$PATH"

    ${builtins.readFile ./bandwidth.sh}
  '';

  pscan = pkgs.writeShellScriptBin "pscan" ''
    export PATH="${pkgs.lib.makeBinPath (with pkgs; [
      nmap
    ])}:$PATH"

    ${builtins.readFile ./pscan.sh}
  '';
in {
  options.programs.utils-net.enable = lib.mkEnableOption "network utilities";

  config = lib.mkIf cfg.enable {
    home.shellAliases = {
      trip = "/run/wrappers/bin/trip";
      arp-scan = "/run/wrappers/bin/arp-scan";
      dig = "doggo";
    };

    home.packages = with pkgs; [
      picocom

      curl
      wget
      ethtool
      iftop
      nethogs
      termshark

      iperf
      bandwidth
      speedtest-go

      nmap
      whois
      dig
      doggo
      pscan

      dirsearch
      cariddi
      dalfox
      sitecheck
    ];
  };
}
