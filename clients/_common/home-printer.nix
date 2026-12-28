# HP DeskJet 2130 lives on the homelab USB print/scan server (CUPS + SANE +
# scanservjs). Scanning goes through https://scan.holzrussen.net.
#
# The queue is provisioned by a tolerant oneshot instead of
# hardware.printers.ensurePrinters: ensurePrinters runs lpadmin in
# cups.service's postStart, and `-m everywhere` queries the server there —
# an unreachable server (e.g. rebuilding on the road) would hang and fail
# the whole rebuild. Here an existing queue is left untouched, and a missing
# one is created with a bounded, failure-tolerant lpadmin that retries on the
# next boot. The PPD is always generated live from the server, so nothing
# can go stale in the repo.
{pkgs, ...}: {
  systemd.services.home-printer = {
    description = "Provision the homelab printer queue (tolerates an unreachable print server)";
    wantedBy = ["multi-user.target"];
    wants = ["network-online.target"];
    after = ["network-online.target"];
    path = [pkgs.cups pkgs.coreutils];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      if lpstat -p HP_DeskJet_2130 >/dev/null 2>&1; then
        exit 0
      fi
      if timeout 30 lpadmin -p HP_DeskJet_2130 -E \
          -v ipp://print.holzrussen.net:631/printers/HP_DeskJet_2130 \
          -m everywhere -L homelab -D "HP DeskJet 2130 All-in-One"; then
        lpadmin -d HP_DeskJet_2130 || true
      else
        echo "homelab print server unreachable; will retry on next boot"
      fi
    '';
  };
}
