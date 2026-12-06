{
  lib,
  config,
  pkgs,
  ...
}: let
  inherit (lib) mkIf;

  enabled = config.stylix.enable && config.programs.tidemail.enable;

  # TideMail custom themes are tiny TOML palettes in
  # ~/.config/tidemail/themes/<name>.toml, selected from config.toml as
  # theme = "user/<name>".
  c = config.lib.stylix.colors.withHashtag;

  theme = {
    label = "Stylix";
    background = c.base00;
    foreground = c.base05;
    accent = c.base0D;
    muted = c.base03;
    selection = c.base02;
    surface = c.base01;
    unread = c.base0B;
  };

  themeFile = (pkgs.formats.toml {}).generate "tidemail-stylix-theme.toml" theme;
in {
  config = mkIf enabled {
    # TideMail refuses to read theme files that are symlinks, so this cannot be
    # an xdg.configFile entry (which Home Manager installs as a symlink).
    home.activation.tidemailStylixTheme = lib.hm.dag.entryAfter ["writeBoundary"] ''
      theme_dir="${config.xdg.configHome}/tidemail/themes"
      run mkdir -p "$theme_dir"
      run install -m 0644 ${themeFile} "$theme_dir/stylix.toml"
    '';

    programs.tidemail.settings.theme = lib.mkDefault "user/stylix";
  };
}
