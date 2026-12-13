{
  lib,
  config,
  ...
}: {
  config = lib.mkIf config.services.syncthing.enable {
    services.syncthing.settings = {
      options.urAccepted = -1;
      devices = {
        "tower-of-power".id = "PKVZ6VE-ENI7R5E-U4FFFH4-EEP6324-2Z3IVID-CKRQ7F3-YBX3EAI-NY5FTQD";
        "xiaomi-15".id = "RA74I3V-6MMZBHA-A6I7XCH-7HGDYPF-WDFNPZX-2WOO3OS-267B4MY-HL7VJA5";
        "hp-430-g7".id = "NJ467AX-LE6UDUN-5PQUZW7-ORDECKC-MWWUZIY-LLYXZ3Q-A2SNZPR-3FE2NQP";
      };
    };
  };
}
