{
  lib,
  config,
  pkgs,
  ...
}: let
  inherit (lib) mkIf;
  inherit (config.lib.deeznuts) mkMimeApps;
  cfg = config.programs.mpv;
  videoOpeners = [
    {
      name = "mpv";
      prio = 10;
    }
    {
      name = "play";
      prio = 60;
    }
    {
      name = "reveal";
      prio = 90;
    }
  ];
in {
  config = mkIf cfg.enable {
    home.packages = [pkgs.termusic];

    # termusic 0.13.2 in nixpkgs is built with `all-backends`, including mpv.
    # The CLI forwards this to termusic-server when launching it, and it also
    # overrides the backend in ~/.config/termusic/server.toml.
    home.sessionVariables.TMS_BACKEND = "mpv";

    programs.mpv = {
      bindings = {
        "+" = "add volume 5";
        "-" = "add volume -5";
        "UP" = "playlist-prev";
        "DOWN" = "playlist-next";
      };

      config = {
        keep-open = true;
        ytdl-format = "bestvideo+bestaudio";
        wayland-content-type = "none";
        target-colorspace-hint = "no";

        osc = "no";
        osd-bar = "no";
        border = "no";
      };

      scripts = with pkgs.mpvScripts; [
        uosc
        evafast
        thumbfast
        dynamic-crop

        youtube-upnext
        sponsorblock-minimal
        # sponsorblock
        quality-menu

        mpris
        memo
        cutter
        easycrop
        videoclip
        mpv-webm
        convert
        chapterskip
      ];
    };

    xdg.mimeApps.defaultApplications = mkMimeApps {
      videos = {
        desktop = "umpv.desktop";
        types = [
          "audio/mpeg"
          "audio/x-wav"
          "audio/vnd.wave"
          "audio/flac"
          "audio/x-flac"
          "audio/ogg"
          "audio/aac"
          "audio/webm"
          "audio/mp4"
          "video/mp4"
          "video/webm"
          "video/x-matroska"
          "video/ogg"
          "video/x-msvideo"
        ];
      };
    };

    programs.yazi = {
      openRulesMerged = {
        "video/mp4" = videoOpeners;
        "video/webm" = videoOpeners;
        "video/*" = videoOpeners;
        "audio/*" = [
          {
            name = "mpv-audio";
            prio = 10;
          }
          {
            name = "play";
            prio = 60;
          }
          {
            name = "reveal";
            prio = 90;
          }
        ];
      };
      settings.opener = {
        mpv = [
          {
            run = ''mpv %s'';
            desc = "mpv";
            for = "unix";
            orphan = true;
          }
        ];

        mpv-audio = [
          {
            run = ''mpv --audio-display=no --volume=70 %s'';
            desc = "Play audio in terminal (mpv)";
            for = "unix";
            block = true;
          }
        ];
      };
    };
  };
}
