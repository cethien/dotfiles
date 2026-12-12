{prefix ? ""}: let
  mkEntry = fullAddress: overrides:
    {
      username = "Administrator";
      domain = "ad.tmspro.shop";
      inherit fullAddress;
    }
    // overrides;

  old = {
    username = "Administrator";
    domain = "ad.tmsproshop.de";
  };

  connections = {
    "windows-admin-center" = mkEntry "10.0.50.10" {};
    "exchange-2019" = mkEntry "172.16.11.202" old;
    "dc-2016" = mkEntry "172.16.11.201" old;
  };
in
  # Prefix every work connection, like the tms- bookmarks and ssh hosts.
  builtins.listToAttrs (map (name: {
    name = prefix + name;
    value = connections.${name};
  }) (builtins.attrNames connections))
