{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkIf;
  cfg = config.services.soloist;
  spotifyEnabled = config.programs.spicetify.enable or false;
  playerctl = lib.getExe pkgs.playerctl;
in {
  config = mkIf cfg.enable {
    sops.secrets.spotify_soloist_api_key = {};
    services.soloist = {
      apiKeyFile = config.sops.secrets.spotify_soloist_api_key.path;
      mpris.enable = true;
    };
    programs.cava.enable = true;

    wayland.windowManager.hyprland.extraLuaFiles = {
      "99-soloist" =
        mkIf (!spotifyEnabled)
        #lua
        ''
          hl.bind("SUPER + M", hl.dsp.exec_cmd("xdg-open https://open.spotify.com", { workspace = hl.defaultWorkspace.spotify }))
          hl.bind("XF86Music", hl.dsp.exec_cmd("xdg-open https://open.spotify.com", { workspace = hl.defaultWorkspace.spotify }))
        '';

      "99-soloist-mpris" =
        mkIf cfg.mpris.enable
        #lua
        ''
          local playerctl = "${playerctl} --player=soloist "

          hl.bind("XF86AudioPlay", hl.dsp.exec_cmd(playerctl .. "play-pause"), { locked = true })
          hl.bind("XF86AudioPause", hl.dsp.exec_cmd(playerctl .. "play-pause"), { locked = true })
          hl.bind("XF86AudioStop", hl.dsp.exec_cmd(playerctl .. "stop"), { locked = true })
          hl.bind("XF86AudioNext", hl.dsp.exec_cmd(playerctl .. "next"), { locked = true })
          hl.bind("XF86AudioPrev", hl.dsp.exec_cmd(playerctl .. "previous"), { locked = true })

          hl.bind("SHIFT + XF86AudioNext", hl.dsp.exec_cmd(playerctl .. "position 5+"), { locked = true })
          hl.bind("SHIFT + XF86AudioPrev", hl.dsp.exec_cmd(playerctl .. "position 5-"), { locked = true })

          hl.bind("ALT + XF86AudioMute", hl.dsp.exec_cmd(playerctl .. "play-pause"), { locked = true })
          hl.bind("ALT + XF86AudioRaiseVolume", hl.dsp.exec_cmd(playerctl .. "volume 0.02+"), { locked = true })
          hl.bind("ALT + XF86AudioLowerVolume", hl.dsp.exec_cmd(playerctl .. "volume 0.02-"), { locked = true })
        '';
    };
  };
}
