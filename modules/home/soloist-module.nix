{
  config,
  lib,
  pkgs,
  osConfig ? {},
  ...
}: let
  inherit (lib) mkEnableOption mkIf mkOption mkPackageOption;
  cfg = config.services.soloist;

  args =
    [
      "--device-name"
      cfg.deviceName
    ]
    ++ lib.optionals (cfg.cacheSize != null) [
      "--cache-size"
      (toString cfg.cacheSize)
    ]
    ++ lib.optionals (cfg.initialVolume != null) [
      "--initial-volume"
      (toString cfg.initialVolume)
    ]
    ++ lib.optionals (cfg.pipewireDevice != null) [
      "--pipewire-device"
      cfg.pipewireDevice
    ]
    ++ lib.optionals (cfg.websocketAddress != null) [
      "--ws"
      cfg.websocketAddress
    ]
    ++ lib.optional cfg.verbose "--verbose"
    ++ cfg.extraArgs;

  start = pkgs.writeShellScript "soloist-start" ''
    apiKey="$(${lib.getExe' pkgs.coreutils "cat"} "$CREDENTIALS_DIRECTORY/soloist-api-key")"
    exec ${lib.getExe cfg.package} \
      --api-key "$apiKey" \
      --data-dir "$STATE_DIRECTORY" \
      --cache-dir "$CACHE_DIRECTORY" \
      ${lib.escapeShellArgs args}
  '';

  # The bridge discovers Soloist's WebSocket through ws.addr/ws.port in
  # SOLOIST_DATA_DIR; point it at the data directory the soloist unit uses.
  mprisStart = pkgs.writeShellScript "soloist-mpris-start" ''
    export SOLOIST_DATA_DIR="''${STATE_DIRECTORY:?soloist data directory is not set}"
    exec ${lib.getExe cfg.mpris.package}
  '';
in {
  options.services.soloist = {
    enable = mkEnableOption "Spotify Soloist, a headless Spotify Connect client";

    package = mkPackageOption pkgs "soloist" {};

    mpris = {
      enable = mkOption {
        type = lib.types.bool;
        default = true;
        description = ''
          Whether to run the `soloist-mpris` bridge alongside the daemon.

          Soloist itself is headless and exposes no MPRIS interface, so without
          the bridge `playerctl`, media keys, and now-playing widgets cannot
          see it. The bridge publishes it on D-Bus as
          `org.mpris.MediaPlayer2.soloist`.
        '';
      };

      package = mkPackageOption pkgs "soloist-mpris" {};
    };

    deviceName = mkOption {
      type = lib.types.nonEmptyStr;
      default =
        if osConfig ? networking && osConfig.networking ? hostName
        then osConfig.networking.hostName
        else config.home.username;
      defaultText = lib.literalExpression "(osConfig.networking.hostName or config.home.username)";
      description = ''
        Name advertised to Spotify Connect controllers on the local network.
        Select this name in the Spotify app to start playback on this device.
        Defaults to the NixOS hostname when Home Manager is integrated with
        NixOS; standalone Home Manager falls back to the username.
      '';
    };

    apiKeyFile = mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      example = "/run/user/1000/secrets/spotify_soloist_api_key";
      description = ''
        File containing the Spotify Soloist API key, normally the path from a
        sops-nix secret such as `config.sops.secrets.spotify_soloist_api_key.path`.

        Generate one from the [Spotify for Developers dashboard](https://developer.spotify.com/dashboard/soloist).
      '';
    };

    initialVolume = mkOption {
      type = lib.types.nullOr (lib.types.ints.between 0 100);
      default = null;
      example = 40;
      description = "Initial volume from 0 to 100.";
    };

    pipewireDevice = mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "alsa_output.usb-foobar-00.analog-stereo";
      description = ''
        Route audio to a specific PipeWire node name or ID instead of the
        system's default audio output.
      '';
    };

    cacheSize = mkOption {
      type = lib.types.nullOr (lib.types.ints.unsigned);
      default = null;
      example = 500;
      description = ''
        Maximum playback cache size in MB. Use 0 for no limit (the default
        when unset). Values must be 0 or at least 100.
      '';
    };

    websocketAddress = mkOption {
      type = lib.types.nullOr lib.types.str;
      default =
        if cfg.mpris.enable
        then "127.0.0.1:0"
        else null;
      defaultText = lib.literalExpression ''if config.services.soloist.mpris.enable then "127.0.0.1:0" else null'';
      description = ''
        Address and port (`ADDR:PORT`) to enable the local WebSocket API on.
        Use port 0 to let the operating system choose a free port.
        Defaults to loopback with an automatic port while the MPRIS bridge is
        enabled, since the bridge follows the daemon over this socket; set to
        null to keep the WebSocket API disabled.
      '';
    };

    verbose = mkOption {
      type = lib.types.bool;
      default = false;
      description = "Enable verbose logging.";
    };

    extraArgs = mkOption {
      type = lib.types.listOf lib.types.str;
      default = [];
      example = ["--verbose"];
      description = ''
        Extra command-line arguments to pass to `soloist`.
        See <https://developer.spotify.com/documentation/soloist/reference/command-line>.
      '';
    };
  };

  config = mkIf cfg.enable (lib.mkMerge [
    {
      assertions = [
        {
          assertion = cfg.apiKeyFile != null;
          message = "services.soloist.apiKeyFile must be set to a file containing your Spotify Soloist API key (generate one at https://developer.spotify.com/dashboard/soloist).";
        }
        {
          assertion = cfg.cacheSize == null || cfg.cacheSize == 0 || cfg.cacheSize >= 100;
          message = "services.soloist.cacheSize must be 0 (no limit) or at least 100 (MB).";
        }
        {
          assertion = !cfg.mpris.enable || cfg.websocketAddress != null;
          message = "services.soloist.mpris.enable requires services.soloist.websocketAddress: the bridge finds Soloist through its local WebSocket.";
        }
      ];

      systemd.user.services.soloist = {
        Unit = {
          Description = "Spotify Soloist headless Spotify Connect client";
          Documentation = ["https://developer.spotify.com/documentation/soloist"];
          After = [
            "graphical-session.target"
            "pipewire.service"
            "sops-nix.service"
          ];
          Requires = ["pipewire.service"];
          PartOf = ["graphical-session.target"];
        };

        Service = {
          ExecStart = start;
          StateDirectory = "soloist";
          StateDirectoryMode = "0700";
          CacheDirectory = "soloist";
          CacheDirectoryMode = "0700";
          LoadCredential = lib.optional (cfg.apiKeyFile != null) "soloist-api-key:${cfg.apiKeyFile}";
          Restart = "on-failure";
          RestartSec = "5s";
          RestartPreventExitStatus = "10";
          NoNewPrivileges = true;
          PrivateTmp = true;
          ProtectSystem = "strict";
          UMask = "0077";
        };

        Install.WantedBy = ["graphical-session.target"];
      };
    }

    (lib.mkIf cfg.mpris.enable {
      systemd.user.services.soloist-mpris = {
        Unit = {
          Description = "Spotify Soloist MPRIS bridge (playerctl, media keys, now-playing widgets)";
          Documentation = ["https://github.com/TobiasVeiga00/soloist-mpris"];
          After = ["soloist.service"];
          # Follows the daemon: starts and stops with it, reconnects across restarts.
          PartOf = ["soloist.service"];
        };

        Service = {
          ExecStart = mprisStart;
          # Same directory the soloist unit passes as --data-dir.
          StateDirectory = "soloist";
          StateDirectoryMode = "0700";
          Restart = "on-failure";
          RestartSec = "5s";
          NoNewPrivileges = true;
          PrivateTmp = true;
          # The bridge keeps its resume state under ~/.local/state, so HOME
          # must stay writable (strict would make the whole tree read-only).
          ProtectSystem = "full";
          UMask = "0077";
        };

        Install.WantedBy = ["soloist.service"];
      };
    })
  ]);
}
