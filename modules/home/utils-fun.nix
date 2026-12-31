{
  lib,
  config,
  pkgs,
  ...
}: let
  inherit (lib) mkIf;
  cfg = config.programs.utils-fun;

  # Behavioral screensaver: asciiquarium while nothing is playing, cava
  # while music is playing, hot-swapped inside one kitty window.
  screensaver = pkgs.writeShellApplication {
    name = "screensaver";
    runtimeInputs = with pkgs; [
      playerctl
      procps # pgrep, fallback when MPRIS is unavailable
      asciiquarium-transparent
      cava
    ];
    text = builtins.readFile ./screensaver.sh;
  };
in {
  options.programs.utils-fun.enable = lib.mkEnableOption "utils for memez";

  config = mkIf cfg.enable {
    # The screensaver visualizes the music, so make sure cava is around
    # with its config even on hosts without services.soloist.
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
      [screensaver]
      ++ (let
        reasonsJson = pkgs.fetchurl {
          url = "https://raw.githubusercontent.com/hotheadhacker/no-as-a-service/refs/heads/main/reasons.json";
          sha256 = "00a16hrbc99i3fcrihg6xf61fip6kc9dbd0brsvrd5kw0zwbjdgm";
        };
        suffContent = builtins.readFile ./suff.txt;
      in
        with pkgs; [
          cmatrix
          asciiquarium-transparent
          hackertyper
          ttysvr
          cowsay
          figlet
          dotacat

          (pkgs.writeShellScriptBin "nope" ''
            ${pkgs.jq}/bin/jq -r '.[]' ${reasonsJson} | shuf -n 1
          '')
          (pkgs.writeShellScriptBin "suff" ''
            cat << 'EOF' | shuf -n 1
            ${suffContent}
            EOF
          '')

          (pkgs.writeShellScriptBin "roll" ''
            echo "https://youtu.be/dQw4w9WgXcQ"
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
