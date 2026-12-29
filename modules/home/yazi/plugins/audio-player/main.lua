--- @sync entry
-- audio-player.yazi - inline audio player for Yazi, backed by a headless mpv.
--
-- Every Yazi instance owns one mpv process and one IPC socket, named after
-- $YAZI_ID, so multiple Yazi terminals never share a player. A detached
-- supervisor (see supervisor.sh) tears the player down when Yazi exits, even
-- if Yazi is killed. Playback state is mirrored into a small file by
-- mpv-status.lua, which keeps the UI poller cheap: it only reads a file
-- instead of spawning a process on every tick. The widget is rendered on the
-- right side of the header line.
--
-- Actions: play, toggle, seek <seconds>, stop, smart-open.

local M = {}

local BAR_WIDTH = 10
local POLL_INTERVAL = 0.25
local TITLE_WIDTH = 32

-- /proc/self refers to the Yazi process, since Lua runs embedded in it.
local function parent_pid()
	local f = io.open("/proc/self/stat", "r")
	if not f then
		return nil
	end
	local line = f:read("*l")
	f:close()
	return line and line:match("^(%d+)")
end

local function paths()
	local base = os.getenv("XDG_RUNTIME_DIR") or "/tmp"
	local id = os.getenv("YAZI_ID")
	if not id or id == "" then
		id = parent_pid() or "0"
	end
	id = id:gsub("[^%w_-]", "_")

	local dir = string.format("%s/yazi-audio-%s", base, id)
	return dir, dir .. "/mpv.sock", dir .. "/state"
end

local function shq(value)
	return "'" .. tostring(value):gsub("'", "'\\''") .. "'"
end

local function exec_ok(cmd)
	return os.execute(cmd) == true
end

local function json_string(value)
	return '"'
		.. tostring(value):gsub('[%z\1-\31\\"]', function(c)
			if c == "\\" or c == '"' then
				return "\\" .. c
			end
			return string.format("\\u%04x", c:byte())
		end)
		.. '"'
end

-- Send one mpv IPC command through the sender helper (socat + JSON).
local function send(opts, args)
	local _, sock = paths()

	local parts = {}
	for _, arg in ipairs(args) do
		local kind = type(arg)
		if kind == "number" or kind == "boolean" then
			parts[#parts + 1] = tostring(arg)
		else
			parts[#parts + 1] = json_string(arg)
		end
	end

	local request = '{"command":[' .. table.concat(parts, ",") .. "]}"
	local cmd = table.concat({
		shq(opts.sender),
		shq(sock),
		shq(request),
		"</dev/null >/dev/null 2>&1",
	}, " ")
	return exec_ok(cmd)
end

local function ensure_supervisor(opts)
	local pid = parent_pid()
	if not pid then
		return false, "cannot determine the Yazi process id"
	end

	local dir = paths()
	local cmd = table.concat({
		shq(opts.supervisor),
		shq(pid),
		shq(dir),
		shq(opts.mpv),
		shq(opts.mpv_script),
		"</dev/null >/dev/null 2>&1",
	}, " ")

	if not exec_ok(cmd) then
		return false, "failed to start the audio backend"
	end
	return true
end

local function read_status()
	local _, _, state = paths()

	local f = io.open(state, "r")
	if not f then
		return nil
	end
	local line = f:read("*l")
	f:close()

	local idle, paused, pos, dur, title =
		(line or ""):match("^(%d+)\t(%d+)\t([%d.]+)\t([%d.]+)\t?(.*)$")
	if not idle then
		return nil
	end

	return {
		idle = idle == "1",
		paused = paused == "1",
		pos = tonumber(pos) or 0,
		dur = tonumber(dur) or 0,
		title = title ~= "" and title or nil,
	}
end

local function fmt_time(seconds)
	seconds = math.max(0, math.floor((seconds or 0) + 0.5))
	return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

local function progress(ratio)
	ratio = math.max(0, math.min(1, ratio or 0))
	local filled = math.floor(ratio * BAR_WIDTH + 0.5)
	if filled >= BAR_WIDTH then
		return string.rep("━", BAR_WIDTH)
	end
	return string.rep("━", filled) .. "╸" .. string.rep("─", BAR_WIDTH - filled - 1)
end

local function render(state)
	if not state.visible then
		return ""
	end

	local ratio = state.dur > 0 and state.pos / state.dur or 0
	local title = ui.truncate(state.title or "", { max = TITLE_WIDTH })

	return ui.Line({
		ui.Span(" "),
		ui.Span(state.paused and "⏸" or "▶"):fg(state.paused and "yellow" or "green"),
		ui.Span(" " .. fmt_time(state.pos)):fg("blue"),
		ui.Span(" " .. progress(ratio)):fg("green"),
		ui.Span(" " .. fmt_time(state.dur)):fg("blue"),
		ui.Span(" ♪ " .. title):fg("magenta"),
		ui.Span(" "),
	})
end

local function notify(content, level)
	ya.notify({
		title = "Audio player",
		content = content,
		level = level or "info",
		timeout = 3,
	})
end

-- Runs in a detached async task; talks to persistent state via ya.sync.
local tick = ya.sync(function(state, generation)
	if state.generation ~= generation then
		return false
	end

	local status = read_status()
	if not status then
		-- No state file: the backend is still starting, or mpv died.
		if ya.time() > (state.grace or 0) then
			state.visible = false
			state.generation = state.generation + 1
			ui.render()
			return false
		end
		return true
	end

	local changed = status.paused ~= state.paused
		or status.pos ~= state.pos
		or status.dur ~= state.dur
		or status.idle ~= state.idle
		or (status.title ~= nil and status.title ~= state.title)

	state.paused = status.paused
	state.pos = status.pos
	state.dur = status.dur
	state.idle = status.idle
	if status.title then
		state.title = status.title
	end

	-- Track ended (mpv went idle): hide the widget after the load grace period.
	if status.idle and ya.time() > (state.grace or 0) then
		state.visible = false
		state.generation = state.generation + 1
		ui.render()
		return false
	end

	if changed then
		ui.render()
	end
	return true
end)

local function start_poller(generation)
	ya.async(function()
		while true do
			ya.sleep(POLL_INTERVAL)
			if not tick(generation) then
				break
			end
		end
	end)
end

function M:setup(opts)
	self.opts = self.opts or {}
	for key, value in pairs(opts or {}) do
		self.opts[key] = value
	end

	if self.registered then
		return
	end
	self.registered = true
	self.visible = false
	self.paused = false
	self.pos = 0
	self.dur = 0
	self.idle = true
	self.generation = 0

	Header:children_add(function()
		return render(self)
	end, 500, Header.RIGHT)
end

function M:entry(job)
	local action = job.args[1]
	local opts = self.opts or {}

	-- Bound to Enter/o: play a lone audio file inline without leaving the
	-- terminal (avoids the opener suspend/resume flash), otherwise run `open`.
	if action == "smart-open" then
		local cur = cx.active and cx.active.current
		local hovered = cur and cur.hovered
		local sel = cx.active and cx.active.selected
		local n_selected = sel and #sel or 0

		if hovered and n_selected == 0 and not hovered.cha.is_dir and not job.args.interactive then
			local mime = hovered:mime()
			if type(mime) == "string" and mime:sub(1, 6) == "audio/" then
				job.args = { "play", tostring(hovered.url) }
				action = "play"
			end
		end

		if action == "smart-open" then
			ya.emit("open", { interactive = job.args.interactive == true })
			return
		end
	end

	if action == "play" then
		local url = job.args[2]
		if type(url) ~= "string" or url == "" then
			url = nil
		end

		-- A path handed over by an opener (`ya emit-to ... play <path>`).
		if url then
			local f = io.open(url, "r")
			if f then
				f:close()
			else
				url = nil -- mangled or missing path: fall back to the hovered file
			end
		end

		if not url then
			local hovered = cx.active.current.hovered
			if not hovered then
				return notify("Nothing hovered", "warn")
			end
			if hovered.cha.is_dir then
				return notify("The hovered item is a directory", "warn")
			end
			url = tostring(hovered.url)
		end

		local ok, err = ensure_supervisor(opts)
		if not ok then
			return notify(err, "error")
		end

		if not send(opts, { "loadfile", url, "replace" }) then
			return notify("mpv is not responding", "error")
		end

		self.visible = true
		self.paused = false
		self.idle = false
		self.pos = 0
		self.dur = 0
		self.title = url:match("([^/]+)$") or url
		self.grace = ya.time() + 2
		self.generation = (self.generation or 0) + 1
		start_poller(self.generation)
		ui.render()
	elseif action == "toggle" then
		if self.visible then
			send(opts, { "cycle", "pause" })
		end
	elseif action == "seek" then
		if self.visible then
			send(opts, { "seek", tonumber(job.args[2]) or 5, "relative" })
		end
	elseif action == "stop" then
		if self.visible then
			send(opts, { "stop" })
		end
		self.visible = false
		self.paused = false
		self.pos = 0
		self.dur = 0
		self.idle = true
		self.generation = (self.generation or 0) + 1
		ui.render()
	else
		notify("Unknown action: " .. tostring(action), "warn")
	end
end

return M
