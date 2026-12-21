{
  lib,
  config,
  pkgs,
  pkgs-unstable,
  ...
}: let
  inherit (lib) mkIf;
  inherit (config.lib.deeznuts) mkMimeApps;

  ui = import ./ui.nix {inherit pkgs pkgs-unstable;};
  languages = import ./languages.nix {inherit pkgs pkgs-unstable;};
  autocomplete = import ./autocomplete.nix {inherit pkgs pkgs-unstable;};

  extraPackages =
    [
      pkgs.genpass
    ]
    ++ (with pkgs-unstable; [
      ripgrep
      fd
    ])
    ++ ui.extraPackages
    ++ autocomplete.extraPackages
    ++ languages.extraPackages;

  genpass-nvim = pkgs-unstable.vimUtils.buildVimPlugin {
    name = "genpass-nvim";
    src = ./plugins/genpass;
    dependencies = [pkgs.genpass];
  };

  floatty-nvim = pkgs-unstable.vimUtils.buildVimPlugin {
    pname = "floatty-nvim";
    version = "2.1.0";
    src = pkgs.fetchFromGitHub {
      owner = "ingur";
      repo = "floatty.nvim";
      rev = "ba6c7cd828474084001d131fc0160fcb3bbef6d2";
      hash = "sha256-hU+3FV08UXru1H6kwBqlw1IS1EsyUbPzdFL1div4kMI=";
    };
  };

  plugins = with pkgs-unstable.vimPlugins;
    [
      mini-nvim
      auto-session
      scope-nvim
      floatty-nvim

      # genpass-nvim

      csvview-nvim
      rest-nvim
    ]
    ++ ui.plugins
    ++ autocomplete.plugins
    ++ languages.plugins;

  initLua = lib.mkMerge [
    (lib.mkBefore ''
      ${builtins.readFile ./init.lua}
      ${ui.initLua}
      ${languages.initLua}
      ${autocomplete.initLua}
    '')
    (lib.mkAfter ''require("scratchpad")'')
  ];
in {
  config = mkIf config.programs.neovim.enable {
    programs.neovim = {
      # pinned to stable: unstable 0.13.0 + stable wrapNeovimUnstable mismatch breaks the wrapper (nvim.desktop rename)
      package = pkgs.neovim-unwrapped;
      viAlias = true;
      vimAlias = true;
      inherit extraPackages plugins initLua;

      withRuby = false;
      withPython3 = false;
    };
    stylix.targets.neovim.enable = false;

    home.packages = [pkgs-unstable.nvimpager];
    home.shellAliases.v = "nvim";
    home.sessionVariables = {
      EDITOR = "nvim";
      MANPAGER = "nvim --clean +Man!";
    };

    programs.tmux.resurrectPluginProcesses = [''"~nvim->nvim"''];
    xdg.mimeApps.defaultApplications = mkMimeApps {
      text = {
        desktop = "nvim.desktop";
        types = [
          "text/plain"
          "text/x-c"
          "text/x-c++"
          "text/x-java"
          "text/x-python"
          "text/x-shellscript"
          "text/x-makefile"
          "text/x-chdr"
          "text/x-csrc"
          "text/x-c++hdr"
          "text/x-c++src"
          "text/x-patch"
          "text/x-tex"
          "text/x-perl"
          "text/x-rustsrc"
          "text/x-go"
          "text/x-lua"
          "text/x-sql"
          "text/x-markdown"
          "text/markdown"
          "text/x-log"
          "text/x-readme"
          "text/x-copying"
          "text/x-authors"
          "text/x-install"
          "text/x-cmake"
          "text/x-yaml"
          "text/x-toml"
          "text/x-ini"
          "text/x-properties"
          "text/x-po"
          "text/x-sass"
          "text/x-scss"
          "text/css"
          "application/javascript"
          "application/x-javascript"
          "application/json"
          "application/ld+json"
          "application/xml"
          "text/xml"
          "application/x-sh"
          "application/x-shellscript"
          "inode/x-empty"
        ];
      };
    };
  };
}
