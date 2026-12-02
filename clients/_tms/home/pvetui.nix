{
  config,
  lib,
  ...
}: let
  inherit (lib) mkForce;

  # pvetui expects the Proxmox API token split into user/realm/token_id.
  # These come from the token IDs stored in sops under tms/pve:
  #   cluster -> bsotnikow@pve!pve-tui
  #   node_c  -> root@pam!pve-tui
  cluster = {
    user = "bsotnikow";
    realm = "pve";
  };
  nodeC = {
    user = "root";
    realm = "pam";
  };
  tokenId = "pve-tui";

  common = {
    token_id = tokenId;
    insecure = true;
    ssh_user = "root";
    ssh_keyfile = "~/.ssh/id_ed25519";
  };

  # Only the secrets are injected through sops-nix; everything else stays
  # declarative and ends up in the generated config.
  secretProfiles = {
    pve-node-a.token_secret = config.sops.placeholder."tms/pve/cluster/token_secret";
    pve-node-b.token_secret = config.sops.placeholder."tms/pve/cluster/token_secret";
    pve-node-c.token_secret = config.sops.placeholder."tms/pve/node_c/token_secret";
  };

  pvetuiSettings = lib.recursiveUpdate config.programs.pvetui.settings {
    profiles = secretProfiles;
  };
in {
  sops.secrets = {
    "tms/pve/cluster/token_secret" = {};
    "tms/pve/node_c/token_secret" = {};
  };

  programs.pvetui.settings = {
    # pvetui tries to age-encrypt any cleartext token_secret after a successful
    # connection, which would create an unused .age-identity/.age-recipient.
    # Point its key storage at a non-directory so that step cannot write keys;
    # the config itself is read-only and managed through sops-nix.
    age_dir = "/dev/null";

    # The two cluster nodes are one logical Proxmox cluster; connect to one
    # healthy member and fail over automatically.
    default_profile = "infra";
    group_settings."infra".mode = "aggregate";

    profiles = {
      pve-node-a =
        common
        // cluster
        // {
          addr = "https://10.0.10.5:8006";
          groups = ["infra"];
        };

      pve-node-b =
        common
        // cluster
        // {
          addr = "https://10.180.80.250:8006";
          groups = ["infra"];
        };

      pve-node-c =
        common
        // nodeC
        // {
          addr = "https://10.0.10.7:8006";
          groups = ["infra"];
        };
    };
  };

  # pvetui rewrites a config containing cleartext token secrets with its own
  # age key after connecting. Keep the sops-rendered file read-only so it
  # cannot replace the sops-nix managed config.
  sops.templates."pvetui-config" = {
    content = lib.generators.toYAML {} pvetuiSettings;
    path = "${config.xdg.configHome}/pvetui/config.yml";
    mode = "0400";
  };

  # The sops template above owns this file instead of the module-generated
  # settings file.
  xdg.configFile."pvetui/config.yml".enable = mkForce false;
}
