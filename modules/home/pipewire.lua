-- Shared PipeWire / SwayOSD audio helpers (library only, no bindings).
-- Keybindings live in each client's hyprland-*.lua file.

hl.audio = {}

function hl.audio.raise_volume()
	swayosd("--output-volume raise")
end

function hl.audio.lower_volume()
	swayosd("--output-volume lower")
end

function hl.audio.toggle_mic()
	swayosd("--input-volume mute-toggle")
end

function hl.audio.toggle_speakers()
	swayosd("--output-volume mute-toggle")
end

function hl.audio.toggle_afk()
	local mic_handle = io.popen("wpctl get-volume @DEFAULT_AUDIO_SOURCE@")
	local spk_handle = io.popen("wpctl get-volume @DEFAULT_AUDIO_SINK@")
	local mic_res = mic_handle and mic_handle:read("*a") or ""
	local spk_res = spk_handle and spk_handle:read("*a") or ""
	if mic_handle then
		mic_handle:close()
	end
	if spk_handle then
		spk_handle:close()
	end

	if not mic_res:find("MUTED") or not spk_res:find("MUTED") then
		os.execute("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ 1")
		os.execute("wpctl set-mute @DEFAULT_AUDIO_SINK@ 1")
		swayosd("--custom-icon system-lock-screen --custom-message 'AFK (Muted)'")
	else
		os.execute("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ 0")
		os.execute("wpctl set-mute @DEFAULT_AUDIO_SINK@ 0")
		swayosd("--custom-icon user-available --custom-message 'Welcome Back'")
	end
end

function hl.audio.focused_action(action, amount)
	local active_window = hl.get_active_window()
	if not (active_window and active_window.pid) then
		return
	end

	local op
	if action == "volume" then
		op = string.format([[wpctl set-volume -l 1.0 "$id" %s]], amount)
	elseif action == "mute" then
		op = [[wpctl set-mute "$id" toggle]]
	else
		return
	end

	-- Async: pw-dump|jq + blocking io.popen/os.execute stall Hyprland's input
	-- thread; on rapid knob repeats this freezes games. Fire-and-forget.
	local pid = active_window.pid
	local cmd = string.format(
		[[pw-dump 2>/dev/null | jq -r '.[] | select(.info.props["application.process.id"] == %d) | .id' | while IFS= read -r id; do [ -n "$id" ] && %s; done >/dev/null 2>&1 &]],
		pid,
		op
	)
	os.execute(cmd)
end
