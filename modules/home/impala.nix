{pkgs, ...}: let
  netz-preview = pkgs.writeShellScriptBin "netz-preview" ''
    export PATH="${pkgs.lib.makeBinPath (with pkgs; [
      networkmanager
      iproute2
      gawk
      gnugrep
      jq
      qrencode
      tailscale
    ])}:$PATH"

    ${builtins.readFile ./fzf-net-preview.sh}
  '';

  netz = pkgs.writeShellScriptBin "netz" ''
    export PATH="${pkgs.lib.makeBinPath (with pkgs; [
      fzf
      networkmanager
      iproute2
      tailscale
      jq
      impala
      zbar
      libnotify
      netz-preview
    ])}:$PATH"

    ${builtins.readFile ./fzf-net.sh}
  '';

  netz-wifi = pkgs.writeShellScriptBin "netz-wifi" ''
    export PATH="${pkgs.lib.makeBinPath [pkgs.networkmanager]}:$PATH"

    if nmcli -t -f TYPE device 2>/dev/null | grep -qx "wifi"; then
      exec ${pkgs.impala}/bin/impala
    else
      exec ${netz}/bin/netz
    fi
  '';
in {
  home.packages = with pkgs; [
    impala
    netz
    netz-wifi
  ];

  wayland.windowManager.hyprland.extraLuaFiles = {
    "99-utils-net" =
      # lua
      ''
        Modal("netz", { binds = {
            "SUPER + SHIFT + N",
        } })

        Modal("impala", {
            exec = "netz-wifi",
            binds = {
                "SUPER + N",
            },
        })
      '';
  };
}
