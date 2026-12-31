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
      general = {
        framerate = 240;
        autosens = 1;
        bar_width = 2;
        bar_spacing = 1;
        lower_cutoff_freq = 40;
        higher_cutoff_freq = 12000;
        bar_height = 80;
      };

      input = mkIf soloistEnabled {
        method = "pipewire";
        source = "spotify";
      };

      output = {
        orientation = "horizontal";
      };

      smoothing = {
        monstercat = 1;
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
