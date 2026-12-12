{pkgs ? null}: let
  raw = {
    "Host magento" = {HostName = "10.0.30.40";};
    "Host timas" = {HostName = "10.0.30.25";};
    "Host toja-new" = {HostName = "10.0.30.22";};
    "Host weclapp-test" = {HostName = "10.0.30.60";};
    "Host weclapp" = {HostName = "10.0.30.21";};
    "Host nextcloud" = {HostName = "10.0.30.30";};
    "Host rclone" = {HostName = "10.0.30.24";};
    "Host services-prod" = {HostName = "10.0.30.20";};

    "Host services-admin" = {HostName = "10.0.30.10";};
    "Host backups" = {HostName = "10.0.30.11";};

    "Host auth" = {HostName = "10.0.30.12";};
    "Host dns-01" = {HostName = "10.0.30.5";};
    "Host dns-02" = {HostName = "10.0.30.6";};

    "Host wp-test" = {
      HostName = "10.180.80.92";
      User = "sysadmin";
    };
    "Host toja" = {
      HostName = "10.102.99.210";
      User = "root";
    };

    "Host wac" = {
      HostName = "10.0.50.10";
      User = "administrator@ad.tmspro.shop";
    };

    "Host dc-01" = {
      HostName = "10.0.50.5";
      User = "administrator@ad.tmspro.shop";
    };

    "Host dc-02" = {
      HostName = "10.0.50.6";
      User = "administrator@ad.tmspro.shop";
    };

    # --- INFRA
    "Host truenas" = {
      HostName = "10.180.80.87";
      User = "truenas_admin";
    };
    "Host pi" = {HostName = "10.0.10.20";};
    "Host pve-node-a" = {
      HostName = "10.0.10.5";
      User = "root";
    };
    "Host pve-node-b" = {
      HostName = "10.0.10.6";
      User = "root";
    };
    "Host pve-node-c" = {
      HostName = "10.0.10.7";
      User = "root";
    };

    # --- EXTERNAL
    "Host hetzner-staging" = {HostName = "65.108.1.248";};
    "Host maxcluster-prod" = {
      HostName = "109.71.72.118";
      User = "web-user";
    };
    "Host maxcluster-staging" = {
      HostName = "109.71.72.244";
      User = "web-user";
    };
    "Host kasserver-cdn" = {
      HostName = "w01516e3.kasserver.com";
      User = "ssh-w01516e3";
    };
  };

  # Prefix every work host alias, like the tms- bookmarks.
  prefixHosts = prefix: settings:
    builtins.listToAttrs (map (key: {
      name =
        if builtins.substring 0 5 key == "Host "
        then "Host ${prefix}${builtins.substring 5 (builtins.stringLength key) key}"
        else key;
      value = settings.${key};
    }) (builtins.attrNames settings));

  toSshConfigString = settings: let
    toBlock = key: attrs: let
      header =
        if builtins.substring 0 5 key == "Host " || builtins.substring 0 6 key == "Match "
        then key
        else "Host ${key}";
      lines = map (k: "  ${k} ${toString attrs.${k}}") (builtins.attrNames attrs);
    in
      "${header}\n" + (builtins.concatStringsSep "\n" lines);
  in
    builtins.concatStringsSep "\n\n" (map (key: toBlock key settings.${key}) (builtins.attrNames settings));
in {
  inherit raw;

  asIncludePath = prefix: extraAttrs: let
    finalRaw = builtins.mapAttrs (name: hostAttrs: extraAttrs // hostAttrs) (prefixHosts prefix raw);
  in
    toString (pkgs.writeText "tms-ssh-config" (toSshConfigString finalRaw));
}
