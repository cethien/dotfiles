{
  lib,
  config,
  pkgs,
  ...
}: let
  inherit (lib) mkIf;
  cfg = config.programs.bottom;

  # Ephemeral TUI cycler: a PID-scoped, self-destructing tmux server holding
  # btm + systemctl-tui. Zero lingering servers/sockets after closing.
  sysmon-cycle = pkgs.writeShellScriptBin "sysmon-cycle" ''
    SOCKET="cycle-$$"
    SOCKET_PATH=""

    cleanup() {
      tmux -L "$SOCKET" kill-server 2>/dev/null || true
      # tmux may leave the socket file behind even after the server is gone.
      if [ -n "$SOCKET_PATH" ]; then
        rm -f "$SOCKET_PATH" 2>/dev/null || true
      fi
    }
    trap cleanup EXIT INT TERM HUP

    # The popup/modal inherits $TMUX from the outer server; always target
    # our own socket explicitly instead.
    unset TMUX

    tmux -L "$SOCKET" -f /dev/null new-session -d -s cycle -n btm btm
    tmux -L "$SOCKET" new-window -t cycle -n sys systemctl-tui

    tmux -L "$SOCKET" set -g status off
    tmux -L "$SOCKET" set -g escape-time 0

    # prefix-free cycling (checked against hyprland/tmux configs: no conflicts)
    tmux -L "$SOCKET" bind -n M-Tab next-window
    tmux -L "$SOCKET" bind -n F1 select-window -t 0
    tmux -L "$SOCKET" bind -n F2 select-window -t 1

    SOCKET_PATH="$(tmux -L "$SOCKET" display-message -p '#{socket_path}')"

    # destroy-unattached must be enabled atomically with the attach: setting
    # it while still unattached would destroy the session immediately.
    tmux -L "$SOCKET" set -g destroy-unattached on \; attach-session -t cycle
  '';
in {
  config = mkIf cfg.enable {
    home.packages = [sysmon-cycle];

    wayland.windowManager.hyprland.extraLuaFiles = {
      "99-bottom" =
        # lua
        ''
          Modal("btm", {
            exec = "${sysmon-cycle}/bin/sysmon-cycle",
            binds = {
            	"SUPER + P",
            }
          })
        '';
    };

    home.shellAliases = {
      top = "btm --basic";
      htop = "btm --basic";
    };

    programs.tmux.keybindings = [
      {
        key = "p";
        action = "display-popup -w 85% -h 80% -E ${sysmon-cycle}/bin/sysmon-cycle";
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
