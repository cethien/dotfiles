{
  lib,
  pkgs,
  pkgs-unstable,
  config,
  ...
}: let
  inherit (lib) mkOption types mkIf;
  cfg = config.programs.rofi;
  font = config.stylix.fonts.sansSerif.name or "NotoSans Nerd Font";
  foregroundColor = "#${config.lib.stylix.colors.base05 or "cdd6f4"}";
  emojiFont = let
    name = config.stylix.fonts.emoji.name or "Noto Color Emoji";
    size = config.stylix.fonts.sizes.popups or 14;
  in "${name} ${toString (size + 8)}";
  searchFont = let
    name = config.stylix.fonts.sansSerif.name or "NotoSans Nerd Font";
    size = config.stylix.fonts.sizes.popups or 14;
  in "${name} ${toString size}";

  powerMenu = pkgs.writeShellScript "rofi-power" (
    builtins.replaceStrings ["__CHOICES__" "__FONT__" "__COLOR__"] [cfg.powermenu.options font foregroundColor]
    (builtins.readFile ./rofi-power.sh)
  );
  emoji = pkgs.writeShellScript "rofi-emoji" ''
    exec ${pkgs.rofimoji}/bin/rofimoji --hidden-descriptions --selector-args=' -theme rofimoji' "$@"
  '';
in {
  options.programs.rofi.powermenu = {
    options = mkOption {
      type = types.str;
      default = "shutdown/suspend/reboot";
    };
  };

  config = mkIf cfg.enable {
    programs.rofi = let
      rofi-theme = import ./rofi-theme.nix {inherit config lib;};
    in {
      inherit (rofi-theme) settings theme;
      package = pkgs-unstable.rofi;
    };

    home.packages = with pkgs-unstable; [gpu-screen-recorder];

    xdg.configFile = {
      "rofimoji.rc".text = ''
        action = type
        skin-tone = neutral
        prompt = "🍞 "
        selector = rofi
      '';
      "rofi/themes/android.rasi".text = builtins.readFile ./android.rasi;
      "rofi/themes/menu.rasi".text = builtins.readFile ./menu.rasi;
      "rofi/themes/window.rasi".text = builtins.readFile ./window.rasi;
      "rofi/themes/power.rasi".text = builtins.readFile ./power.rasi;
      "rofi/themes/rofimoji.rasi".text = builtins.replaceStrings ["__EMOJI_FONT__" "__SEARCH_FONT__"] [emojiFont searchFont] (builtins.readFile ./rofimoji.rasi);
    };

    wayland.windowManager.hyprland.extraLuaFiles."99-rofi" = let
      launch = pkgs.writeShellScript "rofi-launch" (builtins.readFile ./rofi-launch.sh);
      screenrecord = pkgs.writeShellScript "rofi-screenrecord" (builtins.readFile ./rofi-screenrecord.sh);
    in
      #lua
      ''
        hl.layer_rule({
        	match = { namespace = "rofi" },
        	blur = true,
        	dim_around = true,
        })

        hl.bind("SUPER + Space", hl.dsp.exec_cmd("rofi -show drun -theme android"))
        hl.bind("SUPER + Tab", hl.dsp.exec_cmd("rofi -show window -theme window"))

        hl.bind("SUPER + Escape", hl.dsp.exec_cmd("rofi -show power-menu -modi \"power-menu:${powerMenu}\" -theme power"))
        hl.bind("SUPER + Return", hl.dsp.exec_cmd("${launch}"))
        hl.bind("SUPER + Period", hl.dsp.exec_cmd("${emoji}"))
        hl.bind("SUPER + R", hl.dsp.exec_cmd("${screenrecord}"))
      '';
  };
}
