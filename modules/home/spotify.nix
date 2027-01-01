{
  lib,
  config,
  pkgs,
  pkgs-unstable,
  ...
}: let
  inherit (lib) mkIf;
  cfg = config.programs.spicetify;
  # The spiced package is what the spicetify module installs; launching the
  # plain spotify package would skip the applied theme/extensions.
  spotify = lib.getExe' cfg.spicedSpotify "spotify";
in {
  config = {
    programs.spicetify = {
      spotifyPackage = pkgs-unstable.spotify;
      spicetifyPackage = pkgs-unstable.spicetify-cli;
      spotifywmPackage = pkgs-unstable.spotifywm;
      enabledExtensions = with pkgs.spicePkgs.extensions; [
        adblockify
        hidePodcasts
        autoSkipVideo
        keyboardShortcut
      ];
      enabledCustomApps = with pkgs.spicePkgs.apps; [
        newReleases
        ncsVisualizer
        historyInSidebar
      ];
      enabledSnippets = with pkgs.spicePkgs.snippets; [
        pointer
        fixMainViewWidth
      ];
    };

    stylix.targets.spicetify.enable = false;

    wayland.windowManager.hyprland.extraLuaFiles."99-spotify" =
      mkIf cfg.enable
      #lua
      ''
        hl.bind("SUPER + M", hl.dsp.exec_cmd("${spotify}"))
        hl.bind("XF86Music", hl.dsp.exec_cmd("${spotify}"))

        hl.window_rule({
            match = { class = "^(Spotify)$", },
            workspace = hl.defaultWorkspace.spotify,
        })
      '';
  };
}
