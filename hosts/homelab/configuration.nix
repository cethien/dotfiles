{
  imports = [
    ./disko.nix
    ./home-assistant.nix
    ./homepage
    ./print-scan.nix
  ];

  config = {
    services.caddy.cloudflare-tls.enable = true;
    services.caddy.openFirewall = true;
  };
}
