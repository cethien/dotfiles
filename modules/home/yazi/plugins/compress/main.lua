-- compress.yazi - archive the selected files with 7z or GNU tar.
--
-- The format comes from the extension of the output file entered at the
-- prompt: `.zip` and `.7z` are both handled by 7z (so password encryption
-- works for both), the tar flavours by GNU tar (`zstd -T0` for `.tar.zst`).
--
-- Flags (combinable, e.g. `-pl`):
--   -p  prompt for a password (header encryption is enabled for `.7z`;
--       formats that cannot encrypt are skipped with a notification)
--   -l  prompt for a compression level (0-9)

local TITLE = "Compress"

local FORMATS = {
	["7z"] = true,
	zip = true,
	tar = true,
	tgz = true,
	["tar.gz"] = true,
	["tar.zst"] = true,
}

local ENCRYPTABLE = {
	["7z"] = true,
	zip = true,
}

-- Compound extensions must be matched before the last dotted segment.
local COMPOUND = { "tar.gz", "tar.zst" }

local function notify(content, level)
	return ya.notify({
		title = TITLE,
		content = content,
		level = level or "info",
		timeout = 5,
	})
end

-- Yazi passes `-p`, `-l` and `-pl` through as a single positional argument,
-- so split it into individual flags here.
local function parse_flags(args)
	local flags = {}
	for _, arg in ipairs(args or {}) do
		for flag in arg:gmatch("[pl]") do
			flags[flag] = true
		end
	end
	return flags
end

-- Returns the format (lowercase, without the dot), `nil` when the name has
-- no extension, or `false` when the extension is not supported.
local function detect_format(name)
	local lower = name:lower()
	for _, ext in ipairs(COMPOUND) do
		if lower:sub(-#ext - 1) == "." .. ext then
			return ext
		end
	end
	local ext = lower:match("%.([%w]+)$")
	if not ext then
		return nil
	end
	return FORMATS[ext] and ext or false
end

local function normalize(path)
	local absolute = path:sub(1, 1) == "/"
	local parts = {}
	for part in path:gmatch("[^/]+") do
		if part == ".." then
			if #parts > 0 and parts[#parts] ~= ".." then
				parts[#parts] = nil
			elseif not absolute then
				parts[#parts + 1] = part
			end
		elseif part ~= "." then
			parts[#parts + 1] = part
		end
	end
	local prefix = absolute and "/" or ""
	return prefix .. table.concat(parts, "/")
end

-- Expand `~` to $HOME and resolve relative paths against the Yazi cwd.
local function resolve(path, cwd)
	if path == "~" or path:sub(1, 2) == "~/" then
		path = (os.getenv("HOME") or "~") .. path:sub(2)
	end
	if path:sub(1, 1) ~= "/" then
		path = cwd .. "/" .. path
	end
	return normalize(path)
end

-- Probe by creating and removing a file: exact (read-only mounts, ACLs, ...)
-- and needs no external binary.
local function is_writable(dir)
	local url = fs.unique("file", Url(dir .. "/.yazi-compress-probe"))
	if not url then
		return false
	end
	fs.remove("file", url)
	return true
end

-- Pre-fill for a read-only cwd: `~/Downloads/` if it is writable, `/tmp/`.
local function fallback_value()
	local home = os.getenv("HOME") or "/tmp"
	if is_writable(home .. "/Downloads") then
		return "~/Downloads/"
	end
	return "/tmp/"
end

local function is_dir(path)
	local cha = fs.cha(Url(path), true)
	return cha ~= nil and cha.is_dir
end

local function relative_to(cwd, path)
	local prefix = cwd == "/" and "/" or cwd .. "/"
	if path:sub(1, #prefix) == prefix then
		return path:sub(#prefix + 1)
	end
	return path
end

local get_state = ya.sync(function()
	local tab = cx.active
	local paths = {}
	for _, u in pairs(tab.selected) do
		paths[#paths + 1] = tostring(u)
	end
	if #paths == 0 and tab.current.hovered then
		paths[1] = tostring(tab.current.hovered.url)
	end
	return tostring(tab.current.cwd), paths
end)

local function build(format, target, cwd, files, password, level)
	if format == "7z" or format == "zip" then
		local cmd = Command("7z"):arg("a")
		if format == "zip" then
			cmd:arg("-tzip")
		end
		if level then
			cmd:arg("-mx=" .. level)
		end
		if password then
			cmd:arg("-p" .. password)
			if format == "7z" then
				cmd:arg("-mhe=on")
			end
		end
		return cmd:cwd(cwd):arg(target):arg(files)
	end

	local cmd = Command("tar"):cwd(cwd)
	if format == "tar" then
		cmd:arg("-cf")
	elseif format == "tar.zst" then
		-- zstd only compresses one block per thread by default, so `-T0`
		-- is required to use all cores.
		local zstd = "zstd -T0"
		if level then
			zstd = zstd .. " -" .. level
		end
		cmd:arg("-I"):arg(zstd):arg("-cf")
	else -- tar.gz, tgz
		cmd:arg("-czf")
		if level then
			cmd:env("GZIP", "-" .. level)
		end
	end
	return cmd:arg(target):arg(files)
end

return {
	entry = function(_, job)
		ya.emit("escape", { visual = true })

		local cwd, paths = get_state()
		if #paths == 0 then
			return notify("No file selected", "warn")
		end

		-- Archiving into a read-only cwd (an ISO mounted via udiskie, for
		-- example) would fail, so pre-fill the prompt with a writable
		-- fallback directory instead.
		local value = ""
		if not is_writable(cwd) then
			value = fallback_value()
		end

		local input, event = ya.input({
			title = "Archive name (e.g. archive.7z, ~/Downloads/out.zip):",
			value = value,
			pos = { "top-center", y = 3, w = 60 },
		})
		if event ~= 1 or not input or input == "" then
			return
		end

		-- A plain directory (like the pre-filled `~/Downloads/`) gets a
		-- default file name appended.
		local target = resolve(input, cwd)
		if input:sub(-1) == "/" or is_dir(target) then
			target = target .. "/archive"
		end

		local format = detect_format(target)
		if format == false then
			return notify("Unsupported archive extension: " .. target, "warn")
		elseif not format then
			target, format = target .. ".7z", "7z"
		end

		local flags = parse_flags(job and job.args)

		local password
		if flags.p then
			if ENCRYPTABLE[format] then
				local pw, pw_event = ya.input({
					title = "Password:",
					obscure = true,
					pos = { "top-center", y = 3, w = 40 },
				})
				if pw_event ~= 1 or not pw or pw == "" then
					return
				end
				password = pw
			else
				notify(format .. " does not support password encryption, skipping password.")
			end
		end

		local level
		if flags.l then
			while true do
				local lv, lv_event = ya.input({
					title = "Compression level (0-9):",
					pos = { "top-center", y = 3, w = 40 },
				})
				if lv_event ~= 1 then
					return
				end
				level = tonumber(lv)
				if level and level % 1 == 0 and level >= 0 and level <= 9 then
					break
				end
				notify("Invalid compression level, expected a number from 0 to 9", "warn")
			end
		end

		-- Relative member names keep the archive clean, so strip the cwd
		-- prefix off the selected paths.
		local files = {}
		for _, path in ipairs(paths) do
			files[#files + 1] = relative_to(cwd, path)
		end

		-- The archiver always runs in the cwd of the selected files while
		-- the target is passed as an absolute path.
		notify("Creating " .. target .. " ...")
		local output, err = build(format, target, cwd, files, password, level):output()
		if not output then
			return notify("Failed to run the archiver: " .. tostring(err), "error")
		end
		if not output.status.success then
			local stderr = (output.stderr or ""):gsub("%s+$", "")
			return notify("Failed to create " .. target .. "\n" .. stderr, "error")
		end
		notify("Created " .. target)
	end,
}
