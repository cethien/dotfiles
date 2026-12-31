local asus = "desc:ASUSTek COMPUTER INC VG27AQML1A S9LMQS167913"
local arzopa = "desc:GWD ARZOPA 000000000001"

hl.swayosdMonitor = "DP-1"

hl.defaultWorkspace = {
	game = 3,
	game_launcher = 3,
	browser = 5,
	screensaver = 5,
	chat = 5,
	pip = 5,
	spotify = 5,
	audio = 4,
}

hl.monitor({
	output = asus,
	mode = "highrr",
	position = "auto-center-up",
	scale = 1,
	bitdepth = 10,
	supports_hdr = 1,
	sdrbrightness = 1.2,
	vrr = 2,
})

hl.workspace_rule({
	workspace = "1",
	monitor = asus,
	persistent = true,
	default = true,
})

hl.workspace_rule({
	monitor = asus,
	workspace = "2",
	persistent = true,
})

hl.workspace_rule({
	monitor = asus,
	workspace = "3",
})

hl.workspace_rule({
	monitor = asus,
	workspace = "4",
	persistent = true,
	layout = "monocle",
})

hl.window_rule({
	match = { workspace = "4", float = true },
	center = false,
})

hl.monitor({
	output = arzopa,
	mode = "preferred",
	position = "auto-center-down",
	scale = 1,
})

hl.workspace_rule({
	workspace = "5",
	monitor = arzopa,
	persistent = true,
	default = true,
})

hl.config({
	general = {
		allow_tearing = true,
	},

	render = {
		cm_enabled = true,
		cm_auto_hdr = 1,
		use_fp16 = 2,
	},
})

hl.on("hyprland.start", function()
	hl.exec_cmd("xrandr --output DP-1 --primary")
end)

-- System-wide audio bindings
hl.bind("SUPER + XF86AudioRaiseVolume", hl.audio.raise_volume, { locked = true })
hl.bind("SUPER + XF86AudioLowerVolume", hl.audio.lower_volume, { locked = true })
hl.bind("SUPER + XF86AudioMute", hl.audio.toggle_speakers, { locked = true })
hl.bind("SUPER + ALT + XF86AudioMute", hl.audio.toggle_mic, { locked = true })
hl.bind("SUPER + SHIFT + XF86AudioMute", hl.audio.toggle_afk, { locked = true })

hl.bind("XF86AudioRaiseVolume", function()
	hl.audio.focused_action("volume", "5%+")
end)
hl.bind("XF86AudioLowerVolume", function()
	hl.audio.focused_action("volume", "5%-")
end)
hl.bind("XF86AudioMute", function()
	hl.audio.focused_action("mute")
end)
