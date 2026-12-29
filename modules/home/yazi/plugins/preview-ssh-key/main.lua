--- @since 25.12.29

local M = {}

local function msg(job, s)
	ya.preview_widget(job, ui.Text(s):area(job.area):wrap(ui.Wrap.YES))
end

function M:peek(job)
	-- `-P ""` prevents ssh-keygen from prompting for a passphrase (stdin is
	-- closed by :output()), so encrypted keys fail immediately instead of hanging.
	local output, err = Command("ssh-keygen")
		:arg({ "-y", "-P", "", "-f", tostring(job.file.path) })
		:output()

	if not output then
		return msg(job, "ssh-keygen: " .. tostring(err))
	end

	if output.status.success then
		return ya.preview_widget(job, ui.Text.parse(output.stdout):area(job.area):wrap(ui.Wrap.YES))
	end

	if output.stderr:find("incorrect passphrase", 1, true) then
		return msg(job, "Encrypted private key (passphrase required)")
	end

	if output.stderr:find("UNPROTECTED PRIVATE KEY FILE", 1, true) then
		return msg(job, "Private key permissions are too open (chmod 600)")
	end

	-- Other PEM files (certificates, public keys) fall back to file(1).
	return require("file"):peek(job)
end

function M:seek() end

return M
