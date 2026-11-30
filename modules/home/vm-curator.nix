{
  config,
  lib,
  pkgs,
  pkgs-unstable,
  ...
}: let
  inherit (lib) mkEnableOption mkIf mkOption types;
  cfg = config.programs.vm-curator;

  vmLauncher = pkgs.writeShellApplication {
    name = "vm-launch";
    runtimeInputs = with pkgs; [bash coreutils findutils gnused libnotify pkgs-unstable.rofi];
    text = builtins.readFile ./vm-curator-launch.sh;
  };
in {
  options.programs.vm-curator = {
    enable = mkEnableOption "vm-curator";

    clipboard = mkOption {
      type = types.bool;
      default = false;
      description = ''
        Install virt-viewer, the SPICE client QEMU needs for its spice-app display.
        Clipboard sharing additionally requires switching each VM's display backend
        to spice-app in vm-curator (Management -> Change Display), which adds the
        SPICE guest-agent channel to launch.sh, and a SPICE guest agent running
        inside the guest.
      '';
    };
  };

  config = mkIf cfg.enable {
    home.packages = with pkgs-unstable;
      [vm-curator swtpm vmLauncher] ++ lib.optionals cfg.clipboard [virt-viewer];

    wayland.windowManager.hyprland.extraLuaFiles = mkIf config.wayland.windowManager.hyprland.enable {
      "99-vm-curator".content =
        # lua
        ''
          hl.bind("SUPER + SHIFT + Return", hl.dsp.exec_cmd("${vmLauncher}/bin/vm-launch"))
        '';
    };
  };
}
