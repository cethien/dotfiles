{
  lib,
  config,
  pkgs,
  ...
}: let
  inherit (lib) mkEnableOption mkIf mkOption types;

  cfg = config.programs.tidemail;

  enabledAccounts = lib.filterAttrs (_: a: a.tidemail.enable) config.accounts.email.accounts;

  # tidemail keys accounts by a stable ID. Deriving it from the HM account name
  # keeps the ID stable across regenerations instead of minting a new one each
  # time the config is written.
  accountId = name: builtins.substring 0 32 (builtins.hashString "sha256" "tidemail:${name}");

  mkAccount = name: account: let
    imap = account.imap or {};
    smtp = account.smtp or {};
    tls = v: (v.tls.enable or false);
    strOr = v: fallback:
      if v != null
      then v
      else fallback;
    portOr = v: fallback:
      if v.port != null
      then v.port
      else fallback;

    # Secrets must be substituted by sops at activation time, so reference the
    # sops placeholder here rather than trying to read the secret file now.
    password =
      if account.tidemail.passwordSecret != null
      then config.sops.placeholder.${account.tidemail.passwordSecret}
      else "";
  in
    lib.recursiveUpdate {
      id = accountId name;
      name = name;
      provider = "Custom";
      auth_method = "password";
      imap_host = strOr imap.host "";
      imap_port = portOr imap (
        if tls imap
        then 993
        else 143
      );
      imap_tls = tls imap;
      smtp_host = strOr smtp.host "";
      smtp_port = portOr smtp (
        if tls smtp
        then 465
        else 587
      );
      smtp_tls = tls smtp;
      user = strOr account.userName (strOr account.address "");
      password = password;
      from = strOr account.address "";
      sync_minutes = 0;
      signature = strOr account.signature.text "";
    }
    account.tidemail.extraConfig;

  accountSpecs = lib.mapAttrsToList mkAccount enabledAccounts;

  primaryName =
    lib.findFirst
    (name: enabledAccounts.${name}.primary or false)
    null
    (builtins.attrNames enabledAccounts);

  computedDefault =
    if primaryName != null
    then accountId primaryName
    else if accountSpecs != []
    then (builtins.head accountSpecs).id
    else "";

  settings =
    cfg.settings
    // {
      account = accountSpecs;
      default_account = cfg.settings.default_account or computedDefault;
    };

  configFile = (pkgs.formats.toml {}).generate "tidemail-config.toml" settings;

  hasSecrets = lib.any (a: a.tidemail.passwordSecret != null) (lib.attrValues enabledAccounts);
in {
  options = {
    programs.tidemail = {
      enable = mkEnableOption "tidemail";
      package = mkOption {
        type = types.package;
        default = pkgs.tidemail;
        defaultText = lib.literalExpression "pkgs.tidemail";
        description = "The tidemail package to use.";
      };
      settings = mkOption {
        type = (pkgs.formats.toml {}).type;
        default = {};
        description = "Top-level tidemail settings written to config.toml.";
      };
    };

    accounts.email.accounts = mkOption {
      type = types.attrsOf (types.submodule {
        options.tidemail = {
          enable = mkEnableOption "tidemail for this account";
          passwordSecret = mkOption {
            type = types.nullOr types.str;
            default = null;
            description = ''
              Name of the sops-nix secret holding this account's password.
              The value is rendered into config.toml by sops at activation.
            '';
          };
          extraConfig = mkOption {
            type = (pkgs.formats.toml {}).type;
            default = {};
            description = "Extra fields merged into this account's tidemail config entry.";
          };
        };
      });
    };
  };

  config = mkIf cfg.enable {
    home.packages = [cfg.package];

    # With a sops-managed password the config has to be rendered at activation
    # time so the placeholder can be replaced (same pattern as pvetui).
    sops.templates = mkIf hasSecrets {
      "tidemail-config" = {
        file = configFile;
        path = "${config.xdg.configHome}/tidemail/config.toml";
        mode = "0600";
      };
    };

    # Without secrets the config is a plain declarative file.
    xdg.configFile = mkIf (!hasSecrets) {
      "tidemail/config.toml".source = configFile;
    };
  };
}
