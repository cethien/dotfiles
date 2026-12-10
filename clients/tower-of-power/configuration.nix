{
  config,
  lib,
  pkgs,
  ...
}: let
  user = config.users.users.cethien;
in {
  imports = [
    ../_common/configuration.nix
    ./disko.nix
  ];
  config = {
    # work
    services.tailscale = {
      enable = true;
      extraSetFlags = ["--operator=${user.name}"];
    };

    programs.steam.enable = true;
    services.flatpak.enable = true;

    # nvidia gpu
    services.xserver.videoDrivers = ["nvidia"];
    hardware.graphics.enable = true;
    hardware.nvidia = {
      open = true;
      package = config.boot.kernelPackages.nvidiaPackages.stable;
    };

    # Low-latency realtime audio only on the desktop. `musnix` sets the
    # performance CPU governor and realtime limits, so it stays off on laptops.
    musnix.enable = true;
    services.pipewire.lowLatency = {
      enable = true;
      quantum = 256;
      rate = 48000;
    };

    # services.pipewire.active-mic = "alsa_input.usb-3142_Fifine_Microphone-00.mono-fallback";

    hardware = {
      enableRedistributableFirmware = true;
      enableAllFirmware = true;

      bluetooth.settings = {
        General = {
          SecureConnections = "off";
          JustWorksRepairing = "always";

          ControllerMode = "bredr";
          FastConnectable = "true";
        };
      };

      logitech.wireless.enable = true;
      xpadneo.enable = true;

      # scanner
      sane.extraBackends = [pkgs.hplipWithPlugin];
    };
    services.printing.drivers = [pkgs.hplipWithPlugin];

    services.udev.packages = with pkgs; [
      game-devices-udev-rules
      logitech-udev-rules
    ];

    services.udev.extraRules = ''
      # 8BitDo Controller
      KERNEL=="hidraw*", ATTRS{idProduct}=="6012", ATTRS{idVendor}=="2dc8", MODE="0660", GROUP="input"
      KERNEL=="hidraw*", ATTRS{idProduct}=="6012", ATTRS{idVendor}=="2dc8", MODE="0660", TAG+="uaccess"
      KERNEL=="hidraw*", KERNELS=="*2DC8:6012*", MODE="0660", GROUP="input"
      KERNEL=="hidraw*", KERNELS=="*2DC8:6012*", MODE="0660", TAG+="uaccess"

      # Keychron Q11 Ultra 8K
      KERNEL=="hidraw*", ATTRS{idVendor}=="3434", MODE="0666", TAG+="uaccess"
      SUBSYSTEM=="input", ATTRS{idVendor}=="3434", ENV{LIBINPUT_IGNORE_DEVICE}="0"
      SUBSYSTEM=="input", ATTRS{name}=="Keychron Keychron Ultra-Link 8K*", MODE="0666", TAG+="uaccess", ENV{LIBINPUT_IGNORE_DEVICE}="0"
    '';

    virtualisation = {
      docker.enable = true;
      libvirtd.enable = true;
    };

    boot = {
      plymouth = {
        theme = "rings_2";
        themePackages = with pkgs; [
          (adi1090x-plymouth-themes.override {
            selected_themes = ["rings_2"];
          })
        ];
      };
    };
  };
}
