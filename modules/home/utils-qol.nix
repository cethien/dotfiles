{
  lib,
  config,
  pkgs,
  pkgs-unstable,
  ...
}: let
  inherit (lib) mkIf;
  cfg = config.programs.utils-qol;

  markdownOpeners = [
    {
      name = "edit";
      prio = 10;
    }
    {
      name = "glow";
      prio = 20;
    }
    {
      name = "vivify";
      prio = 40;
    }
    {
      name = "reveal";
      prio = 90;
    }
  ];
  folderOpeners = [
    {
      name = "edit";
      prio = 10;
    }
    {
      name = "glow";
      prio = 20;
    }
    {
      name = "open";
      prio = 60;
    }
    {
      name = "reveal";
      prio = 90;
    }
  ];
  htmlOpeners = [
    {
      name = "lynx";
      prio = 10;
    }
    {
      name = "edit";
      prio = 20;
    }
    {
      name = "open";
      prio = 60;
    }
    {
      name = "reveal";
      prio = 90;
    }
  ];
  epubOpeners = [
    {
      name = "epr";
      prio = 10;
    }
    {
      name = "bk";
      prio = 20;
    }
    {
      name = "open";
      prio = 60;
    }
    {
      name = "reveal";
      prio = 90;
    }
  ];

  freeze = pkgs.writeShellScriptBin "freeze" ''
    set -e
    file="$PWD/$(${pkgs.coreutils}/bin/date +%Y%m%d_%H%M%S)_terminal.png"

    if [ "$#" -eq 0 ]; then
      if [ -t 0 ]; then
        printf 'usage: freeze <command> [args...] OR <command> | freeze\n' >&2
        exit 2
      fi

      input=$(${pkgs.coreutils}/bin/mktemp)
      trap 'rm -f "$input"' EXIT
      ${pkgs.coreutils}/bin/cat >"$input"
      ${lib.getExe pkgs-unstable.charm-freeze} --language ansi --window -o "$file" "$input" </dev/null
    else
      command=$(printf '%q ' "$@")
      ${lib.getExe pkgs-unstable.charm-freeze} --execute "$command" --window -o "$file" </dev/null
    fi

    printf 'saved %s\n' "$file" >&2
  '';

  burnIso = pkgs.writeShellScriptBin "burn-iso" ''
    set -euo pipefail

    iso="''${1:?usage: burn-iso <image.iso>}"
    base=$(${pkgs.coreutils}/bin/basename "$iso")
    lower=$(printf '%s' "$base" | ${pkgs.coreutils}/bin/tr '[:upper:]' '[:lower:]')

    case "$lower" in
      win*.iso|*windows*.iso)
        dev=$(${pkgs.util-linux}/bin/lsblk -dpno NAME,SIZE,MODEL,TYPE \
          | ${pkgs.gawk}/bin/awk '$NF=="disk" && $1 ~ /^\/dev\/sd/{ $NF=""; sub(/[[:space:]]+$/,""); print }' \
          | ${lib.getExe pkgs-unstable.gum} choose --header="Select target device (WILL BE WIPED)") || exit 1
        dev=$(printf '%s' "$dev" | ${pkgs.gawk}/bin/awk '{print $1}')
        [ -n "$dev" ] || exit 1
        ${lib.getExe pkgs-unstable.gum} confirm "Wipe $dev and write '$base' as Windows (NTFS)?"
        exec sudo ${lib.getExe pkgs-unstable.woeusb} --device "$iso" "$dev" --target-filesystem NTFS
        ;;
      *)
        exec ${lib.getExe pkgs-unstable.caligula} burn "$iso" --root=always -f -z=none -s=skip
        ;;
    esac
  '';
in {
  options.programs.utils-qol.enable = lib.mkEnableOption "qol utils";

  config = mkIf cfg.enable {
    wayland.windowManager.hyprland.extraLuaFiles = {
      "99-utils-qol" =
        # lua
        ''
          Modal("qalc", { binds = {
          	"SUPER + COMMA",
          	"XF86Calculator",
          } })

          Modal("bluetui", { binds = {
          	"SUPER + B",
          	"XF86Bluetooth",
          } })
        '';
    };

    programs.tmux.keybindings = [
      {
        key = "-";
        action = "new-window -an qalc qalc";
      }
    ];

    programs.yazi = {
      openRulesMerged = {
        # `o` opens the editor (yazi default); `O` also offers glow for folders
        "folder/*" = folderOpeners;
        "application/iso9660-image" = [
          "burn-iso"
          {
            name = "open";
            prio = 60;
          }
          {
            name = "reveal";
            prio = 90;
          }
        ];
        "text/markdown" = markdownOpeners;
        "text/x-markdown" = markdownOpeners;
        "text/html" = htmlOpeners;
        "application/xhtml+xml" = htmlOpeners;
        "application/epub+zip" = epubOpeners;
      };
      openUrlRulesMerged = {
        "*.{md,markdown}" = markdownOpeners;
        "*.{htm,html,xhtml}" = htmlOpeners;
        "*.epub" = epubOpeners;
      };
      settings.opener = {
        burn-iso = [
          {
            run = ''${lib.getExe burnIso} %s1'';
            desc = "Burn disk image (auto: caligula/woeusb)";
            block = true;
            for = "unix";
          }
        ];

        glow = [
          {
            run = ''glow -t %s1'';
            desc = "Read Markdown (glow)";
            block = true;
            for = "unix";
          }
        ];
        vivify = [
          {
            run = ''viv %s1'';
            desc = "Live Markdown viewer (Vivify)";
            block = true;
            for = "unix";
          }
        ];
        lynx = [
          {
            run = ''lynx %s1'';
            desc = "Read HTML (Lynx)";
            block = true;
            for = "unix";
          }
        ];
        epr = [
          {
            run = ''epr %s1'';
            desc = "Read EPUB (epr)";
            block = true;
            for = "unix";
          }
        ];
        bk = [
          {
            run = ''bk %s1'';
            desc = "Read EPUB (bk)";
            block = true;
            for = "unix";
          }
        ];
      };
    };

    home.packages = with pkgs-unstable; [
      freeze

      systemctl-tui
      bluetui

      caligula
      woeusb

      # slides
      slides
      marp-cli

      # markdown reader
      glow
      vivify

      # ebooks
      epr
      bk

      # pdf stuff
      poppler-utils
      ghostscript
      img2pdf

      lynx # term browser
    ];

    programs = {
      zoxide.package = pkgs-unstable.zoxide;
      zoxide.options = ["--cmd cd"];

      ripgrep.package = pkgs-unstable.ripgrep;
      ripgrep.arguments = [
        "--max-columns-preview"
        "--colors=line:style:bold"
      ];

      eza = {
        package = pkgs-unstable.eza;
        git = true;
        icons = "always";
        extraOptions = [
          "--group-directories-first"
        ];
      };

      bat.package = pkgs-unstable.bat;
      bat.config = {
        style = "plain";
      };

      less.package = pkgs-unstable.less;
      less.options = {
        RAW-CONTROL-CHARS = true;
        quit-if-one-screen = true;
        ignore-case = true;
        no-init = true;
      };
    };

    home.sessionVariables = {
      PAGER = "less";
    };

    programs.tmux.resurrectPluginProcesses = ["systemctl-tui"];

    home.shellAliases = {
      sysz = "systemctl-tui";

      cdd = "cd ~/Downloads";
      cdc = "cd ~/.config";
      mkdir = "mkdir -p";
      cp = "cp -i";

      cat = "bat";
      tree = "eza -T";
      ps = "${pkgs-unstable.procs}/bin/procs";
      df = "${pkgs-unstable.duf}/bin/duf";
      du = "${pkgs-unstable.gdu}/bin/gdu";

      reload = "source ~/.$(basename $SHELL)rc && clear";
    };
  };
}
