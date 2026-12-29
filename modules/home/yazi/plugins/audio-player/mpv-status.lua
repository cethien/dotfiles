-- mpv-status.lua - mirror mpv playback state for audio-player.yazi.
--
-- mpv runs with YAZI_AUDIO_DIR set by the supervisor. The Yazi plugin polls
-- the state file this script writes, so no IPC round trip is needed per tick.
-- Format: <idle>\t<paused>\t<position>\t<duration>\t<title>

local dir = os.getenv("YAZI_AUDIO_DIR")
if not dir or dir == "" then
	return
end

local state_path = dir .. "/state"
local tmp_path = dir .. "/state.tmp"
local last

local function sanitize(value)
	return (value or ""):gsub("[%z\1-\31]", " "):gsub("%s+$", "")
end

local function write()
	local line = string.format(
		"%d\t%d\t%.3f\t%.3f\t%s",
		mp.get_property_bool("idle-active", false) and 1 or 0,
		mp.get_property_bool("pause", false) and 1 or 0,
		mp.get_property_number("time-pos", 0) or 0,
		mp.get_property_number("duration", 0) or 0,
		sanitize(mp.get_property("media-title"))
	)
	if line == last then
		return
	end

	local f = io.open(tmp_path, "w")
	if not f then
		return
	end
	f:write(line)
	f:close()

	if os.rename(tmp_path, state_path) then
		last = line
	end
end

local function tick()
	write()
	mp.add_timeout(0.3, tick)
end

mp.observe_property("pause", "bool", write)
mp.register_event("file-loaded", write)
mp.register_event("end-file", write)
mp.register_event("playback-restart", write)
mp.add_timeout(0.3, tick)
