{
  lib,
  config,
  pkgs,
  pkgs-unstable,
  ...
}: let
  inherit (lib) mkIf mkEnableOption;
  cfg = config.programs.thunderbird;
  systemctl = lib.getExe' pkgs.systemd "systemctl";

  # Thunderbird allows only one instance per profile: while --headless holds
  # the profile lock, a plain `thunderbird` call is forwarded to it and no
  # window opens. Stop headless before launching the GUI, then resume it.
  launch = pkgs.writeShellScriptBin "thunderbird-launch" ''
    ${lib.optionalString cfg.autostart "${systemctl} --user stop thunderbird-headless.service"}
    ${cfg.package}/bin/thunderbird "$@"
    status=$?
    ${lib.optionalString cfg.autostart "${systemctl} --user start thunderbird-headless.service"}
    exit "$status"
  '';
in {
  options.programs.thunderbird.autostart = mkEnableOption "headless thunderbird autostart";

  config = mkIf cfg.enable {
    programs.thunderbird = {
      package = pkgs-unstable.thunderbird;
      languagePacks = ["en-US" "en-GB" "de"];
      settings = {
        "layers.acceleration.force-enabled" = true;
        "mailnews.start_page.enabled" = true;
        "mailnews.start_page.url" = "https://thunderbird.net/en-US/thunderbird/${pkgs-unstable.thunderbird.version}/releasenotes/";
        "mail.identity.default.compose_html" = true;
        "mail.default_html_action" = 2;
      };
    };

    systemd.user.services.thunderbird-headless = mkIf cfg.autostart {
      Unit = {
        Description = "Thunderbird (headless mail check)";
        After = ["graphical-session.target"];
        PartOf = ["graphical-session.target"];
      };
      Service = {
        ExecStart = "${cfg.package}/bin/thunderbird --headless";
        Restart = "on-failure";
      };
      Install.WantedBy = ["graphical-session.target"];
    };

    # Override thunderbird.desktop so rofi / mailto launchers also go through
    # the wrapper instead of being swallowed by the headless instance.
    xdg.desktopEntries.thunderbird = {
      name = "Thunderbird";
      genericName = "Email Client";
      comment = "Read and write e-mails or RSS feeds, or manage tasks on calendars.";
      exec = "${launch}/bin/thunderbird-launch %U";
      icon = "thunderbird";
      terminal = false;
      startupNotify = true;
      categories = ["Network" "Chat" "Email" "Feed" "GTK" "News"];
      mimeType = [
        "message/rfc822"
        "x-scheme-handler/mailto"
        "text/calendar"
        "text/x-vcard"
      ];
      settings = {
        Keywords = "mail;email;e-mail;messages;rss;calendar;address book;addressbook;chat";
        StartupWMClass = "thunderbird";
      };
      actions.profile-manager-window = {
        name = "Profile Manager";
        exec = "${cfg.package}/bin/thunderbird --ProfileManager";
      };
    };

    services.mako.settings."app-name=Thunderbird" = {
      anchor = "top-right";
      default-timeout = 0;
      border-color = "#0a84ae";
    };

    wayland.windowManager.hyprland.extraLuaFiles."99-thunderbird" =
      # lua
      ''
        local show_thunderbird = function()
        	local w = hl.get_window("class:^(thunderbird)$")
        	if not w then
        		hl.dispatch(hl.dsp.exec_cmd("${launch}/bin/thunderbird-launch"))
        		return
        	end

        	hl.dispatch(hl.dsp.window.move({
        		workspace = "e+0",
        		window = "address:" .. w.address,
        		follow = true,
        	}))
        	hl.dispatch(hl.dsp.focus({ window = "address:" .. w.address }))
        end

        hl.bind("SUPER + SHIFT + F12", show_thunderbird)
        hl.bind("SHIFT + XF86Mail", show_thunderbird)
      '';
  };
}
