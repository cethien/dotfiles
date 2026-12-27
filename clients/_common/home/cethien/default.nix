{
  lib,
  config,
  ...
}: let
  name = "cethien";
  email = "borislaw.sotnikow@gmx.de";
in {
  imports = [
    ./ssh.nix
    ./syncthing.nix
  ];

  config = {
    programs.git.settings.user = {
      inherit name email;
    };

    sops.secrets = {
      "rclone_gdrive/client_id" = {};
      "rclone_gdrive/client_secret" = {};
      "rclone_gdrive/token" = {};
    };

    services.syncthing.settings.folders = {
      storys = {
        id = "storys";
        path = "${config.home.homeDirectory}/storys";
        devices = ["hp-430-g7" "xiaomi-15" "tower-of-power"];
      };
    };

    programs.rclone.remotes."gdrive" = {
      config = {
        type = "drive";
        scope = "drive";
      };
      secrets = {
        client_id = config.sops.secrets."rclone_gdrive/client_id".path;
        client_secret = config.sops.secrets."rclone_gdrive/client_secret".path;
        token = config.sops.secrets."rclone_gdrive/token".path;
      };

      mounts = {
        "" = {
          enable = true;
          mountPoint = "${config.home.homeDirectory}/GDrive";
          options = {
            dir-cache-time = "5000h";
            poll-interval = "10s";
            umask = "002";
            user-agent = "desktop";
          };
        };
      };
    };

    programs.thunderbird.profiles."${name}" = {
      isDefault = true;
      settings = {
        "mail.mst.style" = 1;
      };
    };

    sops.secrets."gmx_app_password" = {};
    accounts = let
      thunderbird = {
        enable = true;
        profiles = ["${name}"];
      };
      gmail = "megustastudiofails@gmail.com";
    in {
      calendar.accounts."${gmail}" = {
        primary = true;
        inherit thunderbird;
        remote = {
          type = "caldav";
          url = "https://apidata.googleusercontent.com/caldav/v2/${gmail}/events/";
          userName = gmail;
        };
      };

      contact.accounts."${gmail}" = {
        inherit thunderbird;
        remote = {
          type = "carddav";
          url = "https://www.googleapis.com/carddav/v1/principals/${gmail}/lists/default/";
          userName = gmail;
        };
      };

      email.accounts."${email}" = {
        realName = "Borislaw Sotnikow";
        address = email;
        userName = email;
        smtp = {
          host = "mail.gmx.net";
          port = 587;
          tls = {
            enable = true;
            useStartTls = true;
          };
        };
        imap = {
          host = "imap.gmx.net";
          port = 993;
          tls.enable = true;
        };
        passwordCommand = "cat ${config.sops.secrets."gmx_app_password".path}";

        primary = true;
        msmtp.enable = true;
        geary.enable = true;
        aerc = {
          enable = true;
          extraAccounts = {
            "enable-folders-sort" = true;
            "folders-sort" = "INBOX,Drafts,Junk,Sent,Trash";
          };
        };
        inherit thunderbird;
      };
    };
  };
}
