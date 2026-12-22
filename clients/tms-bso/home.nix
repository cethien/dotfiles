{
  config,
  lib,
  pkgs,
  ...
}: let
  tmsSsh = import ../_tms/home/ssh.nix {};
in {
  imports = [
    ./home
    ../_tms/home/pvetui.nix
    ../_tms/home/tailscale.nix
  ];

  stylix.image = ../_common/home/wallpapers/bliss_4K.jpg;
  wayland.windowManager.hyprland.extraLuaFiles = {
    "50-tms-bso".content = ./hyprland-tms-bso.lua;
  };

  programs.hyprlock.monitor = "eDP-1";

  home.packages = with pkgs; [
    # winboat
    nextcloud-client
    nextcloud-talk-desktop
    rustdesk
  ];

  services.davmail.enable = true;

  services.network-status.enableLanDegradedCheck = true;

  programs = {
    dbeaver.enable = true;
    slack.enable = true;
    slack.autostart = true;
    thunderbird.enable = true;
    thunderbird.autostart = false;
    libreoffice.enable = true;

    zen-browser = import ./home/zen-browser.nix {inherit config pkgs;};
    rbw.enable = true;

    rbw.settings = import ../_tms/home/bitwarden.nix;

    ssh.settings =
      tmsSsh.raw
      // {
        "Host *" = {
          IdentityFile = "~/.ssh/id_ed25519";
        };
      };
    freerdp.enable = true;
    freerdp.connections = import ../_tms/home/rdp.nix {};

    vm-curator.clipboard = true;
  };
}
