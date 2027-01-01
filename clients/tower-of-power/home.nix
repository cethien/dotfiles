{
  config,
  lib,
  pkgs,
  pkgs-unstable,
  ...
}: let
  tmsSsh = import ../_tms/home/ssh.nix {inherit pkgs;};
in {
  imports = [
    ../_common/home/cethien
  ];

  services.syncthing.enable = true;
  sops.secrets.spotify_soloist_api_key = {};
  services.soloist = {
    enable = true;
    deviceName = "tower-of-power";
    apiKeyFile = config.sops.secrets.spotify_soloist_api_key.path;
  };

  stylix.image = ../_common/home/wallpapers/lake-mountains-rocks-sunrise-daylight-scenery-illustration-3840x2160-3773.jpg;

  wayland.windowManager.hyprland.extraLuaFiles = {
    "50-tower-of-power".content = ./hyprland-tower-of-power.lua;
  };
  programs.hyprlock.monitor = "desc:GWD ARZOPA 000000000001";
  services.mako.settings = {
    output = "DP-1";
    "app-name=Thunderbird".output = "HDMI-A-1";
  };

  services.kdeconnect.enable = true;

  home.packages = with pkgs; [
    cheese
    ausweisapp
    krita
    pkgs-unstable.amethyst-mod-manager
  ];

  programs = {
    # work
    freerdp.enable = true;
    freerdp.connections = import ../_tms/home/rdp.nix {prefix = "tms-";};
    ssh.includes = [
      (tmsSsh.asIncludePath "tms-" {
        User = "bsotnikow";
        IdentityFile = "~/.ssh/id_ed25519_tmsproshop_bsotnikow";
        IdentitiesOnly = "yes";
      })
    ];

    # ---

    logitech-peripherals.enable = true;
    logitech-peripherals.autostart = true;
    keychron.enable = true;

    palworld-save-tools.enable = true;
    pokemmo.enable = true;
    retroarch.enable = true;
    dolphin-emu.enable = true;
    prismlauncher.enable = true;
    r2modman.enable = true;
    heroic.enable = true;
    steam.autostart = true;

    apps-creative.enable = true;
    gimp.enable = true;
    # obs-studio.enable = true;
    renoise.enable = true;

    geary.enable = true;
    libreoffice.enable = true;

    zen-browser = import ./zen-browser.nix {inherit config pkgs;};
    spicetify.enable = true;
    nixcord.enable = true;
    nixcord.autostart = true;

    rofi.powermenu.options = "shutdown/reboot";

    rclone.enable = true;
  };
}
