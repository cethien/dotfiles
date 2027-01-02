{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkIf optionals;
  cfg = config.programs.cava;
  soloistEnabled = config.services.soloist.enable or false;
  hasMixxx = (config.programs.mixxx.enable or false) || builtins.elem pkgs.mixxx config.home.packages;
  hasRenoise = (config.programs.renoise.enable or false) || builtins.elem pkgs.renoise config.home.packages;
in {
  config = mkIf cfg.enable {
    services.pipewire.wireplumber.configs."50-cava-routing" = mkIf soloistEnabled {
      "node.rules" = [
        {
          matches =
            [
              {"application.name" = "~(?i)spotify.*";}
              {"node.name" = "~(?i)spotify.*";}
            ]
            ++ optionals hasMixxx [
              {"application.name" = "~(?i)mixxx.*";}
              {"node.name" = "~(?i)mixxx.*";}
            ]
            ++ optionals hasRenoise [
              {"application.name" = "~(?i)renoise.*";}
              {"node.name" = "~(?i)renoise.*";}
            ];
          actions = {
            update-props = {
              "target.object" = "cava_music_sink";
            };
          };
        }
      ];
    };

    programs.cava.settings = {
      input = mkIf soloistEnabled {
        method = "pipewire";
        source = "cava_music_sink";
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
