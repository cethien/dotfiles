{
  lib,
  config,
  pkgs,
  ...
}: let
  inherit (lib) mkIf;
  cfg = config.programs.utils-fun;

  screensaver = pkgs.writeShellApplication {
    name = "screensaver";
    runtimeInputs = with pkgs; [
      playerctl
      procps
      asciiquarium-transparent
      cava
    ];
    text = builtins.readFile ./screensaver.sh;
  };

  quoteViewer = config.lib.deeznuts.mkArgcBashBin {
    src = ./quote-viewer.sh;
    extraRuntimeDeps = [pkgs.ncurses];
  };

  mkQuote = name: cmd:
    pkgs.writeShellScriptBin name ''
      exec ${lib.getExe quoteViewer} "$@" ${lib.escapeShellArg cmd}
    '';
in {
  options.programs.utils-fun.enable = lib.mkEnableOption "utils for memez";

  config = mkIf cfg.enable {
    programs.cava.enable = lib.mkDefault true;

    wayland.windowManager.hyprland.extraLuaFiles = {
      "99-utils-fun" =
        #lua
        ''
           hl.bind("SUPER + SHIFT + Z", function()
          	local w = hl.get_window("class:screensaver")
          	if w then
          		hl.dispatch(hl.dsp.focus({ window = "address:" .. w.address }))
          	else
          		hl.dispatch(hl.dsp.exec_cmd("kitty --class screensaver -e screensaver"))
          	end
          end)

          hl.window_rule({
          	match = { class = "^(asciiquarium|screensaver)$" },
          	fullscreen = true,
          	workspace = hl.defaultWorkspace.screensaver,
          })
        '';
    };

    home.packages =
      [
        screensaver
        quoteViewer
      ]
      ++ (let
        reasonsJson = pkgs.fetchurl {
          url = "https://raw.githubusercontent.com/hotheadhacker/no-as-a-service/refs/heads/main/reasons.json";
          sha256 = "00a16hrbc99i3fcrihg6xf61fip6kc9dbd0brsvrd5kw0zwbjdgm";
        };
      in
        with pkgs; [
          cmatrix
          asciiquarium-transparent
          hackertyper
          ttysvr
          cowsay
          figlet
          dotacat

          (mkQuote "nope" "${pkgs.jq}/bin/jq -r '.[]' ${reasonsJson} | shuf -n 1")
          (mkQuote "suff" "shuf -n 1 ${./suff.txt}")
          (pkgs.writeShellScriptBin "roll" ''
            xdg-open "https://youtu.be/dQw4w9WgXcQ"
          '')
        ]);

    home.shellAliases = {
      lolcat = "dotacat";
      matrix = "cmatrix";
      pipes = "${pkgs.pipes-rs}/bin/pipes-rs";
      sl = "${pkgs.sl}/bin/sl | ${pkgs.lolcat}/bin/lolcat && clear";
      fortune = ''
        ${pkgs.fortune}/bin/fortune cookie | cowthink -e "$(printf "oo\n**\n__\n^^\n$$\n@@\n==\nxx\n..\n" | shuf | head -n 1)" -C | dotacat
      '';
    };
  };
}
