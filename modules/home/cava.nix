{
  config,
  lib,
  ...
}: let
  inherit (lib) mkIf;
  cfg = config.programs.cava;
  soloistEnabled = config.services.soloist.enable or false;
in {
  config = mkIf cfg.enable {
    programs.cava.settings = {
      input = mkIf soloistEnabled {
        method = "pipewire";
        source = "spotify";
      };

      general = {
        framerate = 240;
        bar_width = 2;
        bar_spacing = 1;
        bar_height = 80;

        autosens = 1;
        lower_cutoff_freq = 35;
        higher_cutoff_freq = 12000;
      };

      output = {
        orientation = "horizontal";
        reverse = 1;
        channels = "stereo";
      };

      smoothing = {
        monstercat = 1;
        noise_reduction = 65;
      };

      color = {
        gradient = 1;
        gradient_count = 3;
        gradient_color_1 = "'#7aa2f7'";
        gradient_color_2 = "'#bb9af7'";
        gradient_color_3 = "'#565f89'";
      };
    };
  };
}
