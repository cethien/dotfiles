{
  lib,
  config,
  pkgs,
  ...
}: let
  inherit (lib) mkIf;
  cfg = config.programs.bottom;
in {
  config = mkIf cfg.enable {
    wayland.windowManager.hyprland.extraLuaFiles = {
      "99-bottom" =
        # lua
        ''
          Modal("btm", { binds = {
          	"SUPER + P",
          } })
        '';
    };

    home.shellAliases = {
      top = "btm --basic";
      htop = "btm --basic";
    };

    programs.tmux.keybindings = [
      {
        key = "p";
        action = "display-popup -w 85% -h 80% -E btm";
      }
    ];

    programs.bottom = {
      settings = {
        # https://bottom.pages.dev/stable/configuration/config-file/
        flags = {
          basic = true;
          rate = 5000;
          temperature_type = "c"; # Celsius
          default_widget_type = "proc";
        };

        cpu = {
          left_legend = true;
        };

        processes = {
          default_tree = true;
          default_memory_value = true;
          disable_advanced_kill = true;
        };

        row = [
          {
            child = [
              {type = "proc";}
            ];
          }
          {
            child = [
              {type = "cpu";}
              {type = "mem";}
            ];
          }
          {
            child = [
              {type = "net";}
              {type = "disk";}
              {type = "temperature";}
            ];
          }
        ];
      };
    };
  };
}
