{
  lib,
  pkgs,
  ...
}: {
  config = {
    # HP DeskJet 2130 All-in-One on USB. HPLIP drives both the CUPS print
    # queue and the SANE scanner side (the 2130 needs the proprietary plugin).
    services.printing = {
      enable = true;
      drivers = [pkgs.hplipWithPlugin];

      # Print server: accept jobs from the LAN and share the queue. Clients
      # on other subnets use a static IPP URI, so no discovery needed there.
      listenAddresses = ["*:631"];
      # CUPS 2.4.20 compares clients by raw address and does not unwrap
      # IPv4-mapped IPv6 addresses. The systemd cups.socket listens dual-stack
      # on [::]:631, so LAN IPv4 clients arrive as ::ffff:a.b.c.d and need
      # the mapped-range masks below in addition to the plain IPv4 ones.
      allowFrom = [
        "localhost"
        "10.0.0.0/8"
        "172.16.0.0/12"
        "192.168.0.0/16"
        "100.64.0.0/10"
        "[::1]"
        "[fc00::]/7"
        "[fe80::]/10"
        "[::ffff:a00:0]/104"
        "[::ffff:ac10:0]/108"
        "[::ffff:c0a8:0]/112"
        "[::ffff:6440:0]/106"
      ];
      browsing = true;
      defaultShared = true;
      openFirewall = true;

      # Accept the LAN hostname for direct web UI / IPP access on port 631
      # (HTTP Host header validation); CUPS still rejects unknown hostnames.
      extraConf = ''
        ServerName print.holzrussen.net
        ServerAlias print.holzrussen.net
      '';
    };

    hardware.printers = {
      ensurePrinters = [
        {
          name = "HP_DeskJet_2130";
          location = "homelab";
          description = "HP DeskJet 2130 All-in-One";
          deviceUri = "hp:/usb/DeskJet_2130_series?serial=CN76K4C100067S";
          model = "HP/hp-deskjet_2130_series.ppd.gz";
          ppdOptions.PageSize = "A4";
        }
      ];
      ensureDefaultPrinter = "HP_DeskJet_2130";
    };

    hardware.sane = {
      enable = true;
      extraBackends = [pkgs.hplipWithPlugin];
    };

    # Web scan UI, listens on 127.0.0.1:8080 by default; exposed via Caddy.
    services.scanservjs.enable = true;

    # DNS-SD advertisement so devices on the server subnet can discover the
    # queue (AirPrint/IPP Everywhere works, cupsd converts server-side).
    services.avahi = {
      enable = true;
      nssmdns4 = true;
      openFirewall = true;
      settings.publish = {
        disable-publishing = false;
        disable-user-service-publishing = false;
        publish-addresses = true;
      };
    };

    # CUPS browsing announcements (TCP 631 is opened by openFirewall above).
    networking.firewall.allowedUDPPorts = [631];

    services.caddy.virtualHosts."scan.holzrussen.net".extraConfig = ''
      import cloudflare_tls
      reverse_proxy 127.0.0.1:8080
    '';

    homelab.homepage.services = lib.mkBefore [
      {
        "ScanservJS" = {
          href = "https://scan.holzrussen.net";
          icon = "mdi-scanner";
          description = "scan server";
        };
      }
      {
        "CUPS" = {
          href = "http://print.holzrussen.net:631";
          icon = "mdi-printer";
          description = "print server";
        };
      }
    ];
  };
}
