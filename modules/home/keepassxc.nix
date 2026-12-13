{
  lib,
  config,
  pkgs,
  pkgs-unstable,
  ...
}: let
  inherit (lib) mkIf;
  inherit (config.lib.deeznuts) mkMimeApps;
  cfg = config.programs.keepassxc;
  uname = config.home.username;
in {
  config = mkIf cfg.enable {
    programs.keepassxc = {
      package = pkgs-unstable.keepassxc;
      settings = {
        Browser = {
          Enabled = true;
          AlwaysAllowAccess = true;
          UpdateBinaryPath = false;
          CustomProxyLocation = "";
          SearchInAllDatabases = true;
        };

        PasswordGenerator = {
          Length = 24;
          SpecialChars = false;
        };

        GUI = {
          AdvancedSettings = true;
          MinimizeOnClose = true;
          MinimizeOnStartup = true;
          MinimizeOnTray = true;
          ShowTrayIcon = true;

          ApplicationTheme = "dark";
          HidePasswords = true;
        };

        General.MinimizeAfterUnlock = false;

        Security = {
          IconDownloadFallback = true;
          QuickUnlock = false;
          LockDatabaseIdle = false;
        };
      };
    };

    services.syncthing.settings = mkIf config.services.syncthing.enable {
      folders.keepass = {
        id = "keepass";
        path = "${config.home.homeDirectory}/.keepass";
        devices = ["hp-430-g7" "xiaomi-15" "tower-of-power"];
      };
    };

    home.file = mkIf config.services.syncthing.enable {
      ".keepass/.stignore".text = ''
        .lock
        *.lock
        *.tmp
      '';
    };

    programs.zen-browser = {
      nativeMessagingHosts = [pkgs-unstable.keepassxc];
      profiles."${uname}".extensions.packages = [
        pkgs.firefox-addons.keepassxc-browser
      ];
    };

    programs.chromium = let
      keepassxcChromiumHost = pkgs.writeTextFile {
        name = "keepassxc-chromium-host";
        destination = "/etc/chromium/native-messaging-hosts/org.keepassxc.keepassxc_browser.json";
        text = builtins.toJSON {
          name = "org.keepassxc.keepassxc_browser";
          description = "KeePassXC integration with Chromium-based browsers";
          path = "${pkgs-unstable.keepassxc}/bin/keepassxc-proxy";
          type = "stdio";
          allowed_origins = [
            "chrome-extension://oboonakemofpalcgghocfoadofidjkkk/"
            "chrome-extension://pdffhmdngciaglkoonimfcmckehcpafo/"
          ];
        };
      };

      keepassxcChromium = pkgs.symlinkJoin {
        name = "keepassxc-with-chromium";
        paths = [pkgs-unstable.keepassxc keepassxcChromiumHost];
      };
    in {
      nativeMessagingHosts = [keepassxcChromium];
      extensions = [
        {id = "oboonakemofpalcgghocfoadofidjkkk";}
      ];
    };

    wayland.windowManager.hyprland.extraLuaFiles."99-keepassxc" =
      # lua
      ''
        hl.bind("SUPER + K", hl.dsp.exec_cmd("keepassxc"))
      '';

    xdg.mimeApps.defaultApplications = mkMimeApps {
      keepass = {
        desktop = "org.keepassxc.KeePassXC.desktop";
        types = [
          "application/x-keepass2"
          "application/x-keepass"
          "application/x-kdbx"
        ];
      };
    };
  };
}
