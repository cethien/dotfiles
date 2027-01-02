{
  config,
  lib,
  pkgs,
  pkgs-unstable,
  inputs,
  ...
}: let
  inherit (lib) mkIf mkOption types sort mapAttrsToList;
  cfg = config.programs.yazi;

  aminurPlugins = builtins.listToAttrs (
    map (name: {
      inherit name;
      value = inputs.yazi-plugins + "/${name}.yazi";
    }) [
      "preview-audio"
      "preview-cbz"
      "preview-epub"
      "preview-font"
      "preview-git"
      "preview-sqlite"
      "preview-systemd"
      "preview-torrent"
      "preview-typst"
      "spot"
      "spot-audio"
      "spot-cbz"
      "spot-image"
      "spot-video"
    ]
  );

  openerType =
    types.coercedTo types.str
    (str: {
      name = str;
      prio = 50;
    })
    (types.submodule {
      options = {
        name = mkOption {type = types.str;};
        prio = mkOption {
          type = types.int;
          default = 50;
        };
      };
    });

  # Inline audio player: a headless mpv per Yazi instance, controlled over a
  # per-instance IPC socket and cleaned up by a detached supervisor.
  audioSupervisor = pkgs.writeShellApplication {
    name = "yazi-audio-supervisor";
    runtimeInputs = [pkgs.coreutils pkgs.util-linux];
    text = builtins.readFile ./plugins/audio-player/supervisor.sh;
  };

  audioSender = pkgs.writeShellApplication {
    name = "yazi-audio-send";
    runtimeInputs = [pkgs.coreutils pkgs.socat];
    text = builtins.readFile ./plugins/audio-player/send.sh;
  };

  # termusic (mpv backend) for multi-file selections and directories.
  termusicOpen = pkgs.writeShellApplication {
    name = "termusic-open";
    runtimeInputs = with pkgs; [
      bash
      coreutils
      findutils
      procps
      termusic
    ];
    text = builtins.readFile ./plugins/audio-player/termusic-open.sh;
  };

  # Default audio opener: one file goes to the inline player, several files
  # go to termusic with its mpv backend.
  audioOpen = pkgs.writeShellApplication {
    name = "yazi-audio-open";
    runtimeInputs = [termusicOpen];
    text = builtins.readFile ./plugins/audio-player/open.sh;
  };
in {
  options = {
    programs.yazi = {
      openRulesMerged = mkOption {
        type = types.attrsOf (types.listOf openerType);
        default = {};
      };
      openUrlRulesMerged = mkOption {
        type = types.attrsOf (types.listOf openerType);
        default = {};
      };
    };
  };

  config = mkIf cfg.enable {
    programs.tmux = {
      resurrectPluginProcesses = ["yazi"];
      keybindings = [
        {
          key = "e";
          action = ''new-window -an yazi yazi "#{pane_current_path}"'';
        }
      ];
    };

    programs.yazi = {
      package = pkgs-unstable.yazi;
      keymap.mgr.prepend_keymap = let
        ripdrag = "${pkgs.ripdrag}/bin/ripdrag";
      in [
        {
          on = "<S-Up>";
          run = "seek -5";
          desc = "Scroll preview up";
        }
        {
          on = "<S-Down>";
          run = "seek 5";
          desc = "Scroll preview down";
        }
        {
          on = "<Enter>";
          run = "plugin audio-player smart-open";
          desc = "Open (play single audio inline)";
        }
        {
          on = "o";
          run = "plugin audio-player smart-open";
          desc = "Open (play single audio inline)";
        }
        {
          on = ["i" "t"];
          run = "plugin audio-player toggle";
          desc = "Audio: toggle play/pause";
        }
        {
          on = ["i" "h"];
          run = "plugin audio-player seek -5";
          desc = "Audio: seek -5s";
        }
        {
          on = ["i" "l"];
          run = "plugin audio-player seek 5";
          desc = "Audio: seek +5s";
        }
        {
          on = ["i" "s"];
          run = "plugin audio-player stop";
          desc = "Audio: stop and hide player";
        }
        {
          on = ["g" "l"];
          run = "cd ~/.local";
          desc = "goto ~/.local";
        }
        {
          on = ["T" "s"];
          run = ''shell 'tmux new-session -A -s "$(basename "$PWD" | tr -c "a-zA-Z0-9_" "_" | sed "s/_$//")"' --block'';
          desc = "Tmux: Create/Attach in current DIR";
        }
        {
          on = ["c" "y"];
          run = ''plugin yank-selected-content'';
          desc = "Copy text content only";
        }

        {
          on = ["<C-d>"];
          run = "shell -- ${ripdrag} -banr %s";
          desc = "Drag Files";
        }

        {
          on = "u";
          run = "plugin restore";
          desc = "Restore last deleted files/folders";
        }
        {
          on = "U";
          run = "plugin restore -- --interactive";
          desc = "Restore deleted files/folders (Interactive)";
        }

        {
          on = ["R" "p" "p"];
          run = "plugin sudo -- paste";
          desc = "sudo paste";
        }
        {
          on = ["R" "P"];
          run = "plugin sudo -- paste --force";
          desc = "sudo paste";
        }
        {
          on = ["R" "r"];
          run = "plugin sudo -- rename";
          desc = "sudo rename";
        }
        {
          on = ["R" "p" "l"];
          run = "plugin sudo -- link";
          desc = "sudo link";
        }
        {
          on = ["R" "p" "r"];
          run = "plugin sudo -- link --relative";
          desc = "sudo link relative path";
        }
        {
          on = ["R" "p" "L"];
          run = "plugin sudo -- hardlink";
          desc = "sudo hardlink";
        }
        {
          on = ["R" "a"];
          run = "plugin sudo -- create";
          desc = "sudo create";
        }
        {
          on = ["R" "d"];
          run = "plugin sudo -- remove";
          desc = "sudo trash";
        }
        {
          on = ["R" "D"];
          run = "plugin sudo -- remove --permanently";
          desc = "sudo delete";
        }
        {
          on = ["R" "m"];
          run = "plugin sudo -- chmod";
          desc = "sudo chmod";
        }

        {
          on = ["g" "m"];
          run = "plugin mount";
          desc = "mounts";
        }

        {
          on = ["c" "a" "a"];
          run = "plugin compress";
          desc = "Archive selected files";
        }
        {
          on = ["c" "a" "p"];
          run = "plugin compress -p";
          desc = "Archive selected files (password)";
        }
        {
          on = ["c" "a" "l"];
          run = "plugin compress -l";
          desc = "Archive selected files (compression level)";
        }
        {
          on = ["c" "a" "u"];
          run = "plugin compress -pl";
          desc = "Archive selected files (password + compression level)";
        }

        {
          on = "p";
          run = "plugin smart-paste";
        }

        {
          on = ["c" "m"];
          run = "plugin chmod";
          desc = "chmod";
        }
        {
          on = ["c" "c"];
          run = "plugin ffmpeg-convert";
          desc = "ffmpeg convert";
        }

        {
          on = ["c" "r"];
          run = "plugin rsync";
          desc = "Copy files using rsync";
        }
        {
          on = ["y"];
          run = [
            "yank"
            "plugin wl-clipboard"
          ];
          desc = "Yank files and copy to system clipboard";
        }
        {
          on = "!";
          run = [''shell "$SHELL" --block''];
          desc = "Open $SHELL here";
        }
        {
          on = ["b" "n"];
          run = ["plugin bookmarks save"];
          desc = "Save current position as a bookmark";
        }
        {
          on = ["b" "b"];
          run = ["plugin bookmarks jump"];
          desc = "Jump to a bookmark";
        }
        {
          on = ["b" "d"];
          run = ["plugin bookmarks delete"];
          desc = "Delete a bookmark";
        }
        {
          on = ["b" "D"];
          run = ["plugin bookmarks delete_all"];
          desc = "Delete all bookmarks";
        }
      ];

      plugins =
        {
          yank-selected-content = ./plugins/yank-selected-content;
          yank-dir-content = ./plugins/yank-dir-content;
          tree-to-clipboard = ./plugins/tree-to-clipboard;
          preview-ssh-key = ./plugins/preview-ssh-key;
          ffmpeg-convert = ./plugins/ffmpeg-convert;
          compress = ./plugins/compress;
          audio-player = {
            package = ./plugins/audio-player;
            setup = true;
            settings = {
              supervisor = lib.getExe audioSupervisor;
              sender = lib.getExe audioSender;
              mpv = lib.getExe pkgs.mpv-unwrapped;
              mpv_script = "${./plugins/audio-player/mpv-status.lua}";
            };
          };
          inherit
            (pkgs-unstable.yaziPlugins)
            mount
            recycle-bin
            git
            githead
            sudo
            chmod
            smart-paste
            jump-to-char
            rsync
            piper
            bookmarks
            wl-clipboard
            ;
        }
        // aminurPlugins;

      initLua =
        #lua
        ''
          require("git"):setup()
          require("githead"):setup()

          require("preview-audio"):setup()
          require("preview-cbz"):setup()
          require("preview-epub"):setup()
          require("preview-font"):setup({})
          require("preview-git"):setup()
          require("preview-sqlite"):setup()
          require("preview-systemd"):setup()
          require("preview-torrent"):setup()
          require("preview-typst"):setup()

          require("spot"):setup()
        '';

      settings.plugin = {
        prepend_fetchers = [
          {
            group = "git";
            url = "*";
            run = "git";
          }
          {
            group = "git";
            url = "*/";
            run = "git";
          }
        ];

        prepend_previewers = [
          {
            # yazi strips the `x-` prefix from file(1) MIME types, so OpenSSH
            # keys are `application/pem-file` and legacy PEM keys `text/ssl-private-key`.
            mime = "{application/pem-file,text/ssl-private-key}";
            run = "preview-ssh-key";
          }
          {
            url = "*.{md,markdown}";
            run = ''piper -- CLICOLOR_FORCE=1 GLOW_IMAGE_PROTOCOL=none GLOW_TEXT_SIZING=off glow -w=$w -s=dark "$1"'';
          }
          {
            url = "*.tar*";
            run = ''piper --format=url -- tar tf "$1"'';
          }
          {
            url = "*/";
            run = ''piper -- eza -TL=3 --color=always --icons=always --group-directories-first --no-quotes "$1"'';
          }
        ];

        prepend_spotters = [
          {
            mime = "audio/mpegurl";
            run = "code";
          }
          {
            mime = "audio/*";
            run = "spot-audio";
          }
          {
            mime = "video/*";
            run = "spot-video";
          }
          {
            mime = "image/*";
            run = "spot-image";
          }
          {
            url = "*.cb{z,r}";
            run = "spot-cbz";
          }
          {
            url = "*/";
            run = "spot";
          }
        ];

        append_spotters = [
          {
            url = "*";
            run = "spot";
          }
        ];
      };

      extraPackages = with pkgs; [
        jq
        fd
        ripgrep
        fzf
        zoxide
        resvg
        file
        poppler-utils
        ffmpeg
        wl-clipboard
        xxhash
        exiftool
        unzip
        unrar
        p7zip
        gnutar
        gzip
        zstd
        imagemagick
        gnome-epub-thumbnailer
        sqlite
        openssh
        aria2
        typst

        pkgs-unstable.glow
        ouch
        rsync
        trash-cli
      ];

      openRulesMerged = {
        # Single audio file: inline player; multiple: termusic with mpv backend
        # (audio-open dispatches on the number of arguments).
        "audio/*" = [
          {
            name = "audio-open";
            prio = 5;
          }
          {
            name = "termusic-audio";
            prio = 15;
          }
        ];
        # `folder/*` is Yazi's MIME for directories, so it is what an
        # `inode/directory` rule would have to match.
        "folder/*" = [
          {
            name = "termusic-audio";
            prio = 70;
          }
        ];
      };

      settings = {
        opener = {
          audio-open = [
            {
              run = "${lib.getExe audioOpen} %s";
              desc = "Inline audio player (termusic for multiple)";
              block = true;
              for = "unix";
            }
          ];
          termusic-audio = [
            {
              run = "${lib.getExe termusicOpen} %s";
              desc = "Play in termusic (mpv backend)";
              block = true;
              for = "unix";
            }
          ];
        };

        open.prepend_rules = let
          mkRules = matchBy:
            mapAttrsToList (pattern: openers: let
              sortedOpeners = sort (a: b: a.prio < b.prio) openers;
            in {
              ${matchBy} = pattern;
              use = map (opener: opener.name) sortedOpeners;
            });

          # Yazi uses only the first matching open rule. Exact MIME rules must
          # therefore precede wildcards such as image/* and video/*.
          ruleBefore = a: b: let
            aPattern = a.mime or a.url;
            bPattern = b.mime or b.url;
            aWildcard = lib.hasInfix "*" aPattern;
            bWildcard = lib.hasInfix "*" bPattern;
          in
            if aWildcard == bWildcard
            then aPattern < bPattern
            else !aWildcard;
        in
          sort ruleBefore
          ((mkRules "url" cfg.openUrlRulesMerged)
            ++ (mkRules "mime" cfg.openRulesMerged));
      };

      shellWrapperName = "y";
    };
  };
}
