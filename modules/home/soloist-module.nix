{
  config,
  lib,
  pkgs,
  osConfig ? {},
  ...
}: let
  inherit (lib) mkEnableOption mkIf mkOption mkPackageOption;
  cfg = config.services.soloist;

  # Spotify serves every Soloist build under a stable, unversioned CDN URL
  # and deletes builds 90 days after their build date. Pinning the tarball
  # in Nix means relying on a Wayback Machine snapshot that rate-limits
  # (HTTP 429) CI and first-time setups, so the service fetches the current
  # build at runtime instead: once when nothing is cached, and again after
  # the daemon exits with status 10 (its "build expired" code).
  fetchUrls = {
    x86_64-linux = "https://soloist-builds.spotifycdn.com/soloist_release_x86_64.tar.gz";
    aarch64-linux = "https://soloist-builds.spotifycdn.com/soloist_release_arm64.tar.gz";
  };

  fetchUrl =
    fetchUrls.${pkgs.stdenv.hostPlatform.system}
      or (throw "services.soloist: unsupported system ${pkgs.stdenv.hostPlatform.system}");

  # Everything the binary needs at runtime: glibc (interpreter + NEEDED),
  # libatomic (NEEDED), and the PipeWire/PulseAudio libraries it dlopens.
  soloistLibPath = lib.makeLibraryPath (with pkgs; [
    glibc
    gcc.cc.lib
    pipewire
    libpulseaudio
  ]);

  ldSo = "${lib.getLib pkgs.glibc}/lib/ld-linux-x86-64.so.2";

  # Downloads the current build from the CDN, patchelfs it against the
  # store paths above, and atomically installs it into CacheDirectory.
  fetch = pkgs.writeShellApplication {
    name = "soloist-fetch";
    runtimeInputs = with pkgs; [
      coreutils
      curl
      gnutar
      patchelf
    ];
    text = ''
      # Usage: soloist-fetch [--force]
      #   (no args): fetch only when no patched binary is cached yet
      #   --force:   re-download unconditionally; used after soloist exits
      #              with status 10 (expired build)
      #
      # The CDN URL is unversioned, so it always serves the current build.

      binDir="''${CACHE_DIRECTORY:?soloist-fetch: CACHE_DIRECTORY is not set}/soloist-fetch"
      bin="$binDir/soloist"
      stamp="$binDir/.libpath"
      lastFetch="$binDir/.last-fetch"
      libPath=${lib.escapeShellArg soloistLibPath}
      ldSo=${lib.escapeShellArg ldSo}
      # Do not hammer the CDN when the freshly fetched build turns out to be
      # expired as well (e.g. Spotify stopped publishing): the start/exit-10/
      # restart loop would otherwise re-download on every restart.
      cooldown=600

      fetch() {
        mkdir -p "$binDir"
        # Leftovers from an interrupted fetch.
        rm -rf "$binDir"/.dl.*
        local tmp
        tmp="$(mktemp -d "$binDir"/.dl.XXXXXX)"
        echo "soloist-fetch: downloading current build from Spotify CDN" >&2
        curl -fsSL --retry 3 --retry-delay 2 --connect-timeout 15 \
          -o "$tmp/soloist.tar.gz" \
          ${lib.escapeShellArg fetchUrl}
        tar -xzf "$tmp/soloist.tar.gz" -C "$tmp"
        if [ ! -f "$tmp/soloist" ]; then
          echo "soloist-fetch: archive does not contain a soloist binary" >&2
          return 1
        fi
        # The archive ships the binary without the write bit (r-xr-xr-x).
        chmod 755 "$tmp/soloist"
        patchelf --set-interpreter "$ldSo" --set-rpath "$libPath" "$tmp/soloist"
        # Atomic rename so a half-patched binary is never visible.
        mv -f "$tmp/soloist" "$bin"
        printf '%s\n' "$libPath" >"$stamp"
        date +%s >"$lastFetch"
        rm -rf "$tmp"
      }

      case "''${1:-}" in
        "")
          if [ ! -x "$bin" ]; then
            fetch
          elif [ "$(cat "$stamp" 2>/dev/null || true)" != "$libPath" ]; then
            # The cached binary was patched against store paths that no
            # longer exist (glibc bump + GC): re-patch instead of downloading.
            echo "soloist-fetch: re-patching cached binary for current store paths" >&2
            patchelf --set-interpreter "$ldSo" --set-rpath "$libPath" "$bin"
            printf '%s\n' "$libPath" >"$stamp"
          fi
          ;;
        --force)
          if [ -s "$lastFetch" ] && [ $(( $(date +%s) - $(cat "$lastFetch") )) -lt "$cooldown" ]; then
            echo "soloist-fetch: refreshed less than $cooldown s ago, skipping" >&2
            exit 0
          fi
          fetch
          ;;
        *)
          echo "soloist-fetch: unknown argument: $1" >&2
          exit 2
          ;;
      esac
    '';
  };

  start = pkgs.writeShellScript "soloist-start" ''
    # First run downloads the binary; later runs are a no-op.
    ${lib.getExe fetch} || exit 1
    # Also exported for the PipeWire/PulseAudio libraries soloist dlopens.
    export LD_LIBRARY_PATH=${lib.escapeShellArg soloistLibPath}''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
    apiKey="$(${lib.getExe' pkgs.coreutils "cat"} "$CREDENTIALS_DIRECTORY/soloist-api-key")"
    exec "$CACHE_DIRECTORY/soloist-fetch/soloist" \
      --api-key "$apiKey" \
      --data-dir "$STATE_DIRECTORY" \
      --cache-dir "$CACHE_DIRECTORY" \
      ${lib.escapeShellArgs args}
  '';

  # Soloist exits with status 10 when its build has expired. Refresh the
  # cached binary before systemd restarts the service (exit status 10 is a
  # failure, so Restart=on-failure brings it back up with the new build).
  refresh = pkgs.writeShellScript "soloist-refresh" ''
    if [ "''${EXIT_CODE:-}" = "exited" ] && [ "''${EXIT_STATUS:-}" = "10" ]; then
      echo "soloist: build expired (exit 10), refreshing from CDN" >&2
      ${lib.getExe fetch} --force || echo "soloist: refresh failed, will retry after restart" >&2
    fi
    exit 0
  '';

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

  # The bridge discovers Soloist's WebSocket through ws.addr/ws.port in
  # SOLOIST_DATA_DIR; point it at the data directory the soloist unit uses.
  mprisStart = pkgs.writeShellScript "soloist-mpris-start" ''
    export SOLOIST_DATA_DIR="''${STATE_DIRECTORY:?soloist data directory is not set}"
    exec ${lib.getExe cfg.mpris.package}
  '';
in {
  options.services.soloist = {
    enable = mkEnableOption "Spotify Soloist, a headless Spotify Connect client";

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
          # Refreshes the cached binary when the daemon exits with status
          # 10 (expired build) before systemd restarts the service.
          ExecStopPost = refresh;
          StateDirectory = "soloist";
          StateDirectoryMode = "0700";
          CacheDirectory = "soloist";
          CacheDirectoryMode = "0700";
          LoadCredential = lib.optional (cfg.apiKeyFile != null) "soloist-api-key:${cfg.apiKeyFile}";
          Restart = "on-failure";
          RestartSec = "5s";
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
