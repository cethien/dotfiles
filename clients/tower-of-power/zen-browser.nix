{
  config,
  pkgs,
}: {
  profiles."${config.home.username}" = let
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
      "deez nuts" = {
        position = 1000;
        icon = "🥙";
      };

      "lets get this bread" = {
        position = 1001;
        icon = "🍞";
        container = containers."tmsproshop.de".id;
      };
    };

    pins = let
      main = config.programs.zen-browser.profiles."${config.home.username}".spaces."deez nuts".id;
      work = config.programs.zen-browser.profiles."${config.home.username}".spaces."lets get this bread".id;
    in {
      "whatsapp" = {
        workspace = main;
        url = "https://web.whatsapp.com/";
        position = 101;
      };

      "calendar" = {
        workspace = main;
        url = "https://calendar.google.com";
        position = 102;
      };

      "youtube" = {
        workspace = main;
        url = "https://www.youtube.com/feed/subscriptions";
        position = 1001;
      };

      "dashboard" = {
        workspace = main;
        url = "https://holzrussen.net";
        position = 1002;
      };

      "slack" = {
        workspace = work;
        url = "https://app.slack.com/client";
        position = 501;
      };
    };
    settings = {
      "media.videocontrols.picture-in-picture.enable-when-switching-tabs.enabled" = true;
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
    inherit pins;
    spacesForce = true;
    inherit spaces;
    inherit settings;
  };
}
