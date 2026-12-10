{
  config,
  pkgs,
}: let
  containers = {
    logged-out = {
      id = 1;
      color = "blue";
      icon = "chill";
    };
    admin = {
      id = 2;
      color = "purple";
      icon = "circle";
    };
    "tailscale/member" = {
      id = 3;
      color = "yellow";
      icon = "vacation";
    };
    "tailscale/admin" = {
      id = 4;
      color = "orange";
      icon = "vacation";
    };
    "quack" = {
      id = 5;
      color = "green";
      icon = "fence";
    };
  };

  spaces = {
    "lets get this bread" = {
      position = 1000;
      icon = "🍞";
    };
    "homework folder" = {
      position = 1001;
      icon = "🦆";
      container = containers."quack".id;
    };
  };

  pins = let
    work = config.programs.zen-browser.profiles."${config.home.username}".spaces."lets get this bread".id;
  in {
    "dashboard" = {
      url = "https://admin.tmspro.shop/";
      position = 1010;
      isEssential = true;
      workspace = work;
    };
    "jira" = {
      url = "https://tmsproshop.atlassian.net/jira";
      position = 1011;
      isEssential = true;
      workspace = work;
    };
    "mails" = {
      url = "https://outlook.tmsproshop.de/";
      position = 1012;
      isEssential = true;
      workspace = work;
    };

    "proxmox" = {
      url = "https://10.0.10.5:8006";
      position = 110;
      workspace = work;
    };
    "pve-node-c" = {
      url = "https://10.0.10.7:8006";
      position = 111;
      workspace = work;
    };
  };
in {
  autostart = true;
  profiles."${config.home.username}" = let
    zen =
      import ../../_tms/home/zen-browser.nix {inherit pkgs;};
  in {
    bookmarks = {
      force = true;
      settings = zen.bookmarks;
    };

    extensions.packages = zen.extensions;

    containersForce = true;
    spacesForce = true;
    pinsForce = true;
    inherit containers spaces pins;
  };
}
