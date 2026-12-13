{
  config,
  lib,
  pkgs,
  pkgs-unstable,
  inputs,
  ...
}: let
  inherit (lib) mkDefault mkIf;
  hl = config.wayland.windowManager.hyprland.enable;
  mg = config.programs.steam.enable || config.programs.heroic.enable || config.programs.prismlauncher.enable;

  inherit (config.lib.deeznuts) mkMimeApps;
  browser = config.deeznuts.defaultBrowser;
in {
  imports = [
    inputs.nix-index-database.homeModules.default
  ];

  config = {
    services = {
      syncthing.enable = mkDefault true;
      restic.enable = mkDefault true;
    };

    programs = {
      nix-index.enable = true;
      nix-index-database.comma.enable = true;
      pay-respects.enable = true;

      bash.enable = true;
      oh-my-posh.enable = true;
      tmux.enable = true;
      ssh.enable = true;
      yazi.enable = true;
      newnote.enable = mkDefault true;
      utils.enable = mkDefault true;
      utils-remote.enable = mkDefault true;
      utils-net.enable = mkDefault true;
      utils-fun.enable = mkDefault true;

      less.enable = true;
      jq.enable = true;
      zoxide.enable = true;
      ripgrep.enable = true;
      fzf.enable = true;
      fd.enable = true;
      eza.enable = true;
      bat.enable = true;
      fastfetch.enable = true;
      bottom.enable = mkDefault true;
      utils-qol.enable = mkDefault true;
      tealdeer.enable = true;
      qalculate.enable = true;

      msmtp.enable = mkDefault true;
      utils-mail.enable = mkDefault true;

      aerc.enable = mkDefault (
        lib.any (a: a.aerc.enable or false) (lib.attrValues (config.accounts.email.accounts or {}))
      );
      tidemail.enable = mkDefault (
        lib.any (a: a.tidemail.enable or false) (lib.attrValues (config.accounts.email.accounts or {}))
      );

      git.enable = mkDefault true;
      lazygit.enable = config.programs.git.enable;
      direnv.enable = true;
      direnv = {
        silent = true;
        nix-direnv.enable = true;
        config.global = {
          hide_env_diff = true;
          warn_timeout = 0;
        };
      };
      sops.enable = true;
      devenv.enable = true;
      devenv.package = pkgs-unstable.devenv;
      # secretspec.enable = true;
      secretspec = {
        package = pkgs-unstable.secretspec;
        settings = {
          defaults = {
            profile = "default";
            provider = "sops";
          };
        };
      };

      neovim.enable = true;
      opencode.enable = true;
      pandoc.enable = true;
      lazysql.enable = true;
      lazysql.package = pkgs-unstable.lazysql;
      gh.enable = mkDefault true;
      pvetui.enable = mkDefault true;
      pvetui.package = pkgs-unstable.pvetui;

      wiremix.enable = mkDefault hl;
      spotify-player.enable = mkDefault true;
      keepassxc.enable = mkDefault hl;
      keepassxc.autostart = mkDefault true;
      zen-browser.enable = mkDefault hl;
      zen-browser.isDefault = mkDefault config.programs.zen-browser.enable;
      aria2.enable = mkDefault config.programs.zen-browser.enable;
      localsend.enable = mkDefault hl;

      mangohud.enable = mkDefault mg;
    };

    userfonts.enable = mkDefault (
      config.programs.libreoffice.enable
      || config.programs.apps-creative.enable
    );

    xdg.enable = true;
    xdg.mimeApps.enable = true;

    xdg.mimeApps.defaultApplications = mkIf (browser != null) (
      mkMimeApps {
        browsers = {
          desktop = browser;
          types = [
            "x-scheme-handler/about"
            "x-scheme-handler/chrome"
            "x-scheme-handler/http"
            "x-scheme-handler/https"
            "x-scheme-handler/unknown"
          ];
        };
      }
    );

    # fonts.fontconfig.enable = true;

    home.packages = with pkgs; [
      curl
      wget
      gnutar
      gzip
      bzip2
      bzip3
      xz
      zip
      unzip
      rar
      p7zip
      file
      yq-go
      caddy

      cht-sh

      parted
      openssl

      ffmpeg

      photoflare
      drawy
      simple-scan
    ];

    home.file."${config.home.homeDirectory}/.hushlogin".text = "https://www.youtube.com/watch?v=dQw4w9WgXcQ";

    sops.age.sshKeyPaths = ["${config.home.homeDirectory}/.ssh/id_ed25519"];

    stylix.enable = true;

    programs.home-manager.enable = true;
    services.home-manager.autoExpire = {
      enable = true;
      frequency = "weekly";
    };
    news.display = "silent";
  };
}
