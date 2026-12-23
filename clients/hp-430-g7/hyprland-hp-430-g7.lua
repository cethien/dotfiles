hl.monitor({
	output = "eDP-1",
	mode = "1920x1080@60",
	position = "0x0",
	scale = 1,
})

-- System-wide audio bindings
hl.bind("XF86AudioMicMute", hl.audio.toggle_mic, { locked = true })
hl.bind("XF86AudioRaiseVolume", hl.audio.raise_volume, { locked = true })
hl.bind("XF86AudioLowerVolume", hl.audio.lower_volume, { locked = true })
hl.bind("XF86AudioMute", hl.audio.toggle_speakers, { locked = true })
