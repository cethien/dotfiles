{
  lib,
  config,
  pkgs,
  pkgs-unstable,
  ...
}: let
  inherit (lib) mkIf;
  inherit (config.lib.deeznuts) mkArgcBashBin;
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

  # Mount an ISO via udisks2 (no root); running it again unmounts/detaches.
  mountIso = mkArgcBashBin {
    src = ./mount-iso.sh;
    extraRuntimeDeps = with pkgs; [
      util-linux
      udisks2
    ];
  };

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

    iso="''${1:?usage: burn-iso <image.iso> [device]}"
    [ -f "$iso" ] || { printf 'burn-iso: not a file: %s\n' "$iso" >&2; exit 1; }
    base=$(${pkgs.coreutils}/bin/basename "$iso")
    lower=$(printf '%s' "$base" | ${pkgs.coreutils}/bin/tr '[:upper:]' '[:lower:]')

    case "$lower" in
      win*.iso|*windows*.iso)
        dev="''${2:-}"
        if [ -z "$dev" ]; then
          choices=$(${pkgs.util-linux}/bin/lsblk -dpno NAME,SIZE,MODEL,TYPE \
            | ${pkgs.gawk}/bin/awk '$NF=="disk" && $1 ~ /^\/dev\/(sd|mmcblk|vd)/ { $NF=""; sub(/[[:space:]]+$/,""); print }')
          [ -n "$choices" ] || { printf 'burn-iso: no removable/USB disks found (looking for /dev/sd*, /dev/mmcblk*, /dev/vd*). Pass device explicitly: burn-iso <image.iso> /dev/sdX\n' >&2; exit 1; }
          dev=$(printf '%s\n' "$choices" \
            | ${lib.getExe pkgs-unstable.gum} choose --header="Select target device (WILL BE WIPED)") || exit 1
        fi
        dev=$(printf '%s' "$dev" | ${pkgs.gawk}/bin/awk '{print $1}')
        [ -b "$dev" ] || { printf 'burn-iso: not a block device: %s\n' "$dev" >&2; exit 1; }
        ${lib.getExe pkgs-unstable.gum} confirm "Wipe $dev and write '$base' as Windows (NTFS)?"

        unmount_dev() {
          for part in $(${pkgs.util-linux}/bin/lsblk -lnpo NAME "$dev" | ${pkgs.coreutils}/bin/tac); do
            sudo ${pkgs.util-linux}/bin/umount "$part" 2>/dev/null || true
            sudo ${pkgs.util-linux}/bin/umount -l "$part" 2>/dev/null || true
          done
        }

        # woeusb fails with "device busy" if target partitions are mounted/auto-remounted
        unmount_dev
        sudo -v

        # desktop automounters (udisks2/GVFS) may remount the fresh NTFS partition while
        # woeusb is running. Keep unmounting host mounts of the target device, but run
        # woeusb in a private mount namespace so this watcher can't disturb its own mounts.
        sudo ${pkgs.util-linux}/bin/findmnt -rn -o SOURCE,TARGET >/dev/null # prime sudo
        stopfile=$(${pkgs.coreutils}/bin/mktemp -u)
        sudo ${pkgs.runtimeShell} -c '
          dev="$1"; findmnt="$2"; umount="$3"; stopfile="$4"
          while [ ! -f "$stopfile" ]; do
            "$findmnt" -rn -o SOURCE,TARGET | while read -r src mnt; do
              case "$src" in
                "$dev"*|"$dev"p*)
                  "$umount" "$mnt" 2>/dev/null || "$umount" -l "$mnt" 2>/dev/null || true
                  ;;
              esac
            done
            sleep 0.2
          done
        ' -- "$dev" "${pkgs.util-linux}/bin/findmnt" "${pkgs.util-linux}/bin/umount" "$stopfile" &
        watcher=$!
        log=$(${pkgs.coreutils}/bin/mktemp)
        cleanup() {
          : >"$stopfile" 2>/dev/null || true
          wait "$watcher" 2>/dev/null || true
          rm -f "$log" "$stopfile"
        }
        trap cleanup EXIT

        set +e
        sudo ${pkgs.util-linux}/bin/unshare --mount --propagation private -- \
          ${lib.getExe pkgs-unstable.woeusb-ng} --device "$iso" "$dev" --target-filesystem NTFS 2>&1 | ${pkgs.coreutils}/bin/tee "$log"
        status=''${PIPESTATUS[0]}
        set -e
        had_error=0
        ${pkgs.gnugrep}/bin/grep -q "^ERROR:" "$log" && had_error=1 || true
        cleanup
        trap - EXIT

        if [ "$status" -ne 0 ] || [ "$had_error" -eq 1 ]; then
          printf '\nwoeusb-ng failed (exit %s). Press Enter to close...' "$status" >&2
          read -r _ || true
          exit "''${status:-1}"
        fi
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
          # mount first: `o` mounts (again = unmount), picker offers the rest
          {
            name = "mount-iso";
            prio = 50;
          }
          {
            name = "burn-iso";
            prio = 60;
          }
          {
            name = "open";
            prio = 70;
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
        mount-iso = [
          {
            run = ''${lib.getExe mountIso} %s1'';
            desc = "Mount ISO (toggle: again = unmount)";
            block = true;
            for = "unix";
          }
        ];

        burn-iso = [
          {
            run = ''${lib.getExe burnIso} %s1'';
            desc = "Burn disk image (auto: caligula/woeusb-ng)";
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
      burnIso
      mountIso

      systemctl-tui
      bluetui

      caligula
      # woeusb-ng intentionally not in PATH/profile (avoids GUI desktop entry); burn-iso calls it by absolute path.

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
