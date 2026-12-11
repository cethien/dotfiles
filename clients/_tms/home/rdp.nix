let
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
in {
  "windows-admin-center" = mkEntry "10.0.50.10" {};

  "timas" = mkEntry "10.102.99.80" {
    username = "LocalAdmin";
    domain = null;
  };
  "exchange-2019" = mkEntry "172.16.11.202" old;
  "dc-2016" = mkEntry "172.16.11.201" old;
}
