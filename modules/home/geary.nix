{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkIf mkEnableOption mkOption types;
  cfg = config.programs.geary;

  gearyAccounts =
    lib.filterAttrs (
      _: account: account.enable && account.geary.enable
    )
    config.accounts.email.accounts;
  accountList = lib.attrValues gearyAccounts;

  userName = account:
    if account.userName != null
    then account.userName
    else account.address;

  transportSecurity = service:
    if !service.tls.enable
    then "none"
    else if service.tls.useStartTls
    then "start-tls"
    else "transport";

  accountId = index: "account_${
    if index < 10
    then "0${toString index}"
    else toString index
  }";

  accountFiles = lib.listToAttrs (lib.imap1 (index: account: {
      name = "geary/${accountId index}/geary.ini";
      value.text = lib.generators.toINI {} {
        Metadata = {
          version = 1;
          status = "enabled";
        };

        Account = {
          ordinal = index;
          label = "";
          prefetch_days = 14;
          save_drafts = true;
          save_sent = true;
          use_signature = false;
          signature = "";
          sender_mailboxes = ''"${account.realName}" <${account.address}>;'';
          service_provider = "other";
        };

        Folders = {
          archive_folder = "";
          drafts_folder = "";
          sent_folder = "";
          junk_folder = "";
          trash_folder = "";
        };

        Incoming = {
          login = userName account;
          remember_password = true;
          host = account.imap.host;
          port = lib.defaultTo 0 account.imap.port;
          transport_security = transportSecurity account.imap;
          credentials = "custom";
        };

        Outgoing = {
          remember_password = true;
          host = account.smtp.host;
          port = lib.defaultTo 0 account.smtp.port;
          transport_security = transportSecurity account.smtp;
          credentials = "use-incoming";
        };
      };
    })
    accountList);

  secretTool = lib.getExe' pkgs.libsecret "secret-tool";
  syncAccountCredentials = account: let
    serviceAttributes = [
      "login"
      (userName account)
      "host"
      account.imap.host
      "proto"
      "IMAP"
    ];
    # secret-tool defaults to org.freedesktop.Secret.Generic, but Geary's
    # libsecret lookup also matches on its own schema name.
    attributes = lib.escapeShellArgs (["xdg:schema" "org.gnome.Geary"] ++ serviceAttributes);
    genericAttributes = lib.escapeShellArgs (
      ["xdg:schema" "org.freedesktop.Secret.Generic"] ++ serviceAttributes
    );
  in
    lib.optionalString (account.passwordCommand != null) ''
      if password="$(${lib.escapeShellArgs account.passwordCommand})"; then
        if [ "$(${secretTool} lookup ${attributes} 2>/dev/null || true)" != "$password" ]; then
          printf '%s' "$password" | ${secretTool} store \
            --label='Geary IMAP password' ${attributes}
        fi
        unset password
        # Remove duplicates created by earlier versions of this sync script.
        ${secretTool} clear ${genericAttributes} 2>/dev/null || true
      else
        echo "geary-sync-credentials: could not read password for ${account.address}" >&2
        exit 1
      fi
    '';

  syncCredentials = pkgs.writeShellScriptBin "geary-sync-credentials" ''
    set -eu
    export XDG_RUNTIME_DIR="''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
    export DBUS_SESSION_BUS_ADDRESS="''${DBUS_SESSION_BUS_ADDRESS:-unix:path=$XDG_RUNTIME_DIR/bus}"
    ${lib.concatMapStrings syncAccountCredentials accountList}
  '';
in {
  options = {
    programs.geary.enable = mkEnableOption "Geary mail client";

    accounts.email.accounts = mkOption {
      type = types.attrsOf (types.submodule {
        options.geary.enable = mkEnableOption "Geary for this email account";
      });
    };
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = lib.all (account: account.imap != null && account.smtp != null) accountList;
        message = "Email accounts enabled for Geary require both IMAP and SMTP settings.";
      }
    ];

    home.packages = [pkgs.geary] ++ lib.optional (accountList != []) syncCredentials;

    # Geary uses the IMAP credentials for SMTP when they are shared. Passwords
    # stay out of the Nix store and are loaded from passwordCommand at runtime.
    xdg.configFile = accountFiles;

    home.activation.gearyCredentials = mkIf (accountList != []) (
      lib.hm.dag.entryAfter ["sops-nix" "writeBoundary"] ''
        if ! ${lib.getExe syncCredentials}; then
          echo "warning: could not sync Geary credentials; unlock GNOME Keyring and run geary-sync-credentials" >&2
        fi
      ''
    );
  };
}
