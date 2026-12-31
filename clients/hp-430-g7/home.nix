{
  config,
  lib,
  pkgs,
  ...
}: let
  tmsSsh = import ../_tms/home/ssh.nix {inherit pkgs;};
in {
  imports = [
    ../_common/home/cethien
    ../_tms/home/tailscale.nix
  ];

  services.syncthing.enable = true;

  sops.secrets.spotify_soloist_api_key = {};
  services.soloist = {
    enable = true;
    deviceName = "hp-430-g7";
    apiKeyFile = config.sops.secrets.spotify_soloist_api_key.path;
  };

  stylix.image = ../_common/home/wallpapers/boy_and_cat_sitting_on_stairs.jpeg;
  wayland.windowManager.hyprland.extraLuaFiles."50-hp-430-g7".content = ./hyprland-hp-430-g7.lua;
  programs.hyprlock.monitor = "eDP-1";

  home.packages = with pkgs; [
    ausweisapp
  ];

  programs.zen-browser.profiles."${config.home.username}" = let
    containers = {
      logged-out = {
        id = 1;
        color = "toolbar";
        icon = "chill";
      };
      admin = {
        id = 2;
        color = "pink";
        icon = "circle";
      };
      "tmsproshop.de" = {
        id = 3;
        color = "green";
        icon = "briefcase";
      };
      "tmsproshop.de/admin" = {
        id = 4;
        color = "purple";
        icon = "briefcase";
      };
    };

    spaces = {
      "lets get this bread" = {
        position = 1001;
        icon = "🍞";
        container = containers."tmsproshop.de".id;
      };
      "on deez road again" = {
        position = 1000;
        icon = "🚄";
      };
    };

    pins = let
      main = config.programs.zen-browser.profiles."${config.home.username}".spaces."on deez road again".id;
      work = config.programs.zen-browser.profiles."${config.home.username}".spaces."lets get this bread".id;
    in {
      "whatsapp" = {
        workspace = main;
        url = "https://web.whatsapp.com/";
        position = 101;
      };

      "discord" = {
        workspace = main;
        url = "https://discord.com/channels/@me";
        position = 102;
      };

      "slack" = {
        workspace = work;
        url = "https://app.slack.com/client";
        position = 501;
      };
    };

    zen = import ../_common/home/cethien/zen.nix {inherit pkgs;};
  in {
    bookmarks = {
      force = true;
      settings = zen.bookmarks;
    };
    extensions.packages = zen.extensions;

    containersForce = true;
    inherit containers;
    spacesForce = true;
    inherit spaces;
    inherit pins;
  };

  programs = {
    geary.enable = true;

    renoise.enable = true;
    mixxx.enable = true;

    freerdp.enable = true;
    freerdp.connections = import ../_tms/home/rdp.nix {prefix = "tms-";};
    ssh.includes = [
      (tmsSsh.asIncludePath "tms-" {
        User = "bsotnikow";
        IdentityFile = "~/.ssh/id_ed25519_tmsproshop_bsotnikow";
        IdentitiesOnly = "yes";
      })
    ];

    rclone.enable = true;
    rbw.enable = true;
    rbw.settings = import ../_tms/home/bitwarden.nix;
  };
}
