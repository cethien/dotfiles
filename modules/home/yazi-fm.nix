{
  lib,
  config,
  pkgs,
  pkgs-unstable,
  ...
}: let
  cfg = config.programs.yazi-fm;
  fileManager1 = pkgs-unstable.org-freedesktop-filemanager1-common;
  yazi = lib.getExe config.programs.yazi.finalPackage;
  kitty = lib.getExe pkgs.kitty;

  # The bundled yazi wrapper expects TERMCMD in the environment and falls
  # back to /usr/bin/kitty, which doesn't exist on NixOS. `ya` (used for
  # ShowItemProperties) must be on PATH as well.
  showWrapper = pkgs.writeShellScript "yazi-filemanager1" ''
    export PATH="${lib.makeBinPath [config.programs.yazi.finalPackage]}:$PATH"
    export TERMCMD="${kitty} --class yazi"
    exec ${fileManager1}/share/org.freedesktop.FileManager1.common/yazi-wrapper.sh "$@"
  '';
in {
  options.programs.yazi-fm.enable = lib.mkEnableOption "yazi as the default file manager";

  config = lib.mkIf cfg.enable {
    home.packages = [fileManager1];

    xdg.mimeApps.defaultApplications."inode/directory" = [
      "yazi.desktop"
    ];

    xdg.desktopEntries.yazi = {
      name = "Yazi";
      genericName = "File Manager";
      comment = "Blazing fast terminal file manager";
      exec = "${kitty} --class yazi -e ${yazi} %f";
      icon = "system-file-manager";
      terminal = false;
      categories = ["System" "FileTools" "FileManager"];
      mimeType = ["inode/directory"];
    };

    # Owns org.freedesktop.FileManager1 for "Show in folder" / "Open
    # containing folder" actions (browsers, archive managers, ...).
    xdg.configFile."org.freedesktop.FileManager1.common/config".text = ''
      cmd=${showWrapper}
    '';

    wayland.windowManager.hyprland.extraLuaFiles = {
      "99-yazi-fm" =
        #lua
        ''
          hl.bind("SUPER + E", hl.dsp.exec_cmd("kitty --class yazi -e yazi"))
        '';
    };
  };
}
