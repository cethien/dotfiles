{
  lib,
  config,
  pkgs,
  pkgs-unstable,
  ...
}: let
  inherit (lib) mkIf;
  cfg = config.programs.spotify-player;

  launcher = pkgs.writeShellScript "spotify-launch" ''
    if ! ${pkgs.procps}/bin/pgrep -f "spotify_player --daemon" >/dev/null; then
      ${lib.getExe cfg.package} --daemon &
    fi

    if command -v spotify >/dev/null 2>&1; then
      exec spotify
    else
      exec ${pkgs.xdg-utils}/bin/xdg-open https://open.spotify.com
    fi
  '';
in {
  config = mkIf cfg.enable {
    programs.spotify-player = {
      package = pkgs-unstable.spotify-player;
      settings = {
        enable_notify = false;
        pause_on_startup = true;
        device = {
          autoplay = true;
          audio_cache = true;
          normalization = true;
        };

        border_type = "Rounded";
        playback_format = "{track} {liked}\n{artists}\n{album}\n{status} {metadata}";
        play_icon = "󰐊";
        pause_icon = "󰏤";
        liked_icon = "󰥲";
        explicit_icon = "󰯹";
      };
    };

    wayland.windowManager.hyprland.extraLuaFiles."99-spotify-player" =
      #lua
      ''
        hl.bind("SUPER + M", hl.dsp.exec_cmd("${launcher}"))
        hl.bind("XF86Music", hl.dsp.exec_cmd("${launcher}"))

        local pl = "spotify_player playback "

        hl.bind("XF86AudioPlay", hl.dsp.exec_cmd(pl .. "play-pause"), { locked = true })
        hl.bind("ALT + XF86AudioMute", hl.dsp.exec_cmd(pl .. "play-pause"), { locked = true })

        hl.bind("XF86AudioNext", hl.dsp.exec_cmd(pl .. "next"), { locked = true })
        hl.bind("XF86AudioPrev", hl.dsp.exec_cmd(pl .. "previous"), { locked = true })

        hl.bind("SHIFT + XF86AudioNext", hl.dsp.exec_cmd(pl .. "seek 5000"), { locked = true })
        hl.bind("SHIFT + XF86AudioPrev", hl.dsp.exec_cmd(pl .. "seek -- -5000"), { locked = true })

        hl.bind("ALT + XF86AudioRaiseVolume", hl.dsp.exec_cmd(pl .. "volume --offset 2"), { locked = true })
        hl.bind("ALT + XF86AudioLowerVolume", hl.dsp.exec_cmd(pl .. "volume --offset -- -2"), { locked = true })
      '';
  };
}
