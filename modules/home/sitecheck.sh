#!/usr/bin/env bash
set -euo pipefail

# @describe Network & security check launcher in tmux
# @meta require-tools tmux,jq,whois,openssl,doggo,curl,nmap,cariddi,dalfox,dirsearch,sqlmap,gum,script
# @meta show-help-with gum format
# @flag -D --deep-search Run deep security & recon audit (2-window tmux layout)
# @arg target! Target domain or URL (e.g., example.com or https://example.com)

# Shared state: TARGET/SESSION/LOGDIR are set by main(), URL/DOMAIN by
# parse_target(), LOGDIR again by pane_dispatch() inside tmux panes.
SELF="$(readlink -f "$0")"
TARGET=""
URL=""
DOMAIN=""
SESSION=""
LOGDIR=""

# Split <raw> into URL (always carrying a scheme) and DOMAIN (bare host:
# no scheme, path, query or port).
parse_target() {
	local raw="$1"

	case "$raw" in
	http://* | https://*) URL="$raw" ;;
	*) URL="https://$raw" ;;
	esac

	DOMAIN="${URL#*://}"
	DOMAIN="${DOMAIN%%[/?#]*}"
	DOMAIN="${DOMAIN%%:[0-9]*}"

	if [[ -z "$DOMAIN" ]]; then
		printf 'sitecheck: cannot extract a host from %q\n' "$raw" >&2
		exit 1
	fi
}

# Section header, old sitecheck style. Raw ANSI instead of gum so the colors
# survive the tee pipe into the log files; a blank line separates sections.
_header() {
	printf '\n\033[1;38;5;%sm>> %s\033[0m\n' "$2" "$1"
}

_warn() {
	gum log --time TimeOnly --level warn "$*"
}

# run_log <log-name> <header> <command> [color]: colored section header in the
# pane; the command runs under a pty (script(1)) so tools keep their colors and
# render progress bars in place (instead of appending one line per frame),
# with the output teed to <log-name>.log.
run_log() {
	local name="$1" header="$2" cmd="$3" color="${4:-39}"
	local log="$LOGDIR/$name.log"

	_header "$header" "$color"
	printf '\n>> %s\n$ %s\n' "$header" "$cmd" >"$log"
	printf '\033[2m$ %s\033[0m\n' "$cmd"
	script -qefc "$cmd" /dev/null 2>&1 | tee -a "$log"
	_tidy_log "$log"
}

# A progress bar redraws its line in place (erase-line + column-0): the pane
# renders that live, but the log would keep every frame (dirsearch: ~3 MB per
# scan). Keep the last visible frame of such a line, and drop the CRs the pty
# adds on top of the program's own line endings.
_tidy_log() {
	awk '
		BEGIN { e = sprintf("%c", 27); re = e "\\[1K" e "\\[0G" }
		{
			n = split($0, frag, re)
			keep = frag[n]
			for (i = n; i >= 1; i--) {
				vis = frag[i]
				gsub(e "\\[[0-9;]*[a-zA-Z]", "", vis)
				gsub(/^[ \r]+|[ \r]+$/, "", vis)
				if (vis != "") { keep = frag[i]; break }
			}
			$0 = keep
			sub(/\r+$/, "")
		}
		{ print }
	' "$1" >"$1.tmp" && mv "$1.tmp" "$1" || rm -f "$1.tmp"
}

# ---------------------------------------------------------------------------
# Old sitecheck checks (same output as the original script)
# ---------------------------------------------------------------------------

# RDAP summary: registrar and the important dates.
_rdap_summary() {
	local rdap_json="$1"
	local registrar created expires

	registrar=$(printf '%s\n' "$rdap_json" | jq -r '.entities[]? | select(.roles[]? == "registrar") | .vcardArray[1][]? | select(.[0] == "fn") | .[3]' 2>/dev/null | head -n 1)
	created=$(printf '%s\n' "$rdap_json" | jq -r '.events[]? | select(.action == "registration") | .eventDate' 2>/dev/null)
	expires=$(printf '%s\n' "$rdap_json" | jq -r '.events[]? | select(.action == "expiration") | .eventDate' 2>/dev/null)

	if [[ -n "$registrar" && "$registrar" != "null" ]]; then
		printf '\033[33mRegistrar:\033[0m %s\n' "$registrar"
	fi
	if [[ -n "$created" && "$created" != "null" ]]; then
		printf '\033[33mCreated:\033[0m   %s\n' "$created"
	fi
	if [[ -n "$expires" && "$expires" != "null" ]]; then
		printf '\033[33mExpires:\033[0m   %s\n' "$expires"
	fi
}

# WHOIS summary: the few interesting lines instead of the whole record.
_whois_summary() {
	local target="$1" whois_raw parsed

	whois_raw=$(whois "$target" 2>/dev/null || true)
	parsed=$(printf '%s\n' "$whois_raw" | grep -iE '^(domain|registrar|created|creation date|expir|updated date|nserver|status):' | head -n 8 || true)

	if [[ -n "$parsed" ]]; then
		printf '%s\n' "$parsed"
	else
		_warn "no readable WHOIS data found"
	fi
}

# SSL/TLS check: status line plus certificate and cipher details.
_ssl_summary() {
	local target="$1" ssl_out

	ssl_out=$(timeout 10 openssl s_client -connect "$target":443 -servername "$target" </dev/null 2>&1 || true)

	if [[ "$ssl_out" == *"BEGIN CERTIFICATE"* ]]; then
		if [[ "$ssl_out" == *"Verify return code: 0 (ok)"* ]]; then
			_header "SSL/TLS Valid" 82
		else
			_header "SSL/TLS Invalid" 196
		fi

		printf '%s\n' "$ssl_out" | openssl x509 -noout -issuer -dates 2>/dev/null
	else
		_header "SSL/TLS Unavailable" 208
		_warn "closed / timeout / no ssl"
	fi
}

# ---------------------------------------------------------------------------
# Panes
# ---------------------------------------------------------------------------

# Fast baseline: RDAP (whois fallback), TLS certificate & cipher, DNS records.
pane_baseline() {
	local rdap_json
	rdap_json=$(curl -sL -m 8 "https://rdap.org/domain/$DOMAIN" 2>/dev/null || true)

	if printf '%s' "$rdap_json" | grep -q '"objectClassName"'; then
		{
			_header "RDAP" 39
			_rdap_summary "$rdap_json"
		} | tee "$LOGDIR/rdap.log"
	else
		{
			_header "WHOIS" 39
			_whois_summary "$DOMAIN"
		} | tee "$LOGDIR/whois.log"
	fi

	{
		_ssl_summary "$DOMAIN"
	} | tee "$LOGDIR/ssl.log"

	local local_ns
	local_ns=$(grep -m1 '^nameserver' /etc/resolv.conf | awk '{print $2}' || true)
	run_log dns "DNS" "doggo '$DOMAIN' A AAAA MX NS TXT CNAME '@${local_ns:-1.1.1.1}'" 33
}

# Minimal fast checks: HTTP(S) server headers + light versioned port scan.
pane_basic_scan() {
	run_log http_headers "HTTP headers" "curl -ILs --max-time 20 '$URL'"
	run_log ports_fast "Port scan (fast)" "nmap -F -sV --version-light '$DOMAIN'"
}

# Detailed service & script port scan.
pane_service_scan() {
	run_log ports_deep "Port scan (deep)" "nmap -sV -sC -Pn '$DOMAIN'"
}

# Live network trace: prefer the capability-wrapped trip, fall back to PATH.
pane_trace() {
	local trip=/run/wrappers/bin/trip
	[[ -x "$trip" ]] || trip=trip

	_header "Trace (trip)" 39
	"$trip" "$DOMAIN"
}

# Wait for cariddi, then fuzz the discovered URLs (dalfox) and probe for SQLi
# (sqlmap).
pane_web_audit() {
	local urls="$LOGDIR/urls.txt"
	local params="$LOGDIR/param_urls.txt"
	local marker="$LOGDIR/.cariddi_done"

	printf 'waiting for cariddi to finish...\n'
	local waited=0
	while [[ ! -f "$marker" && $waited -lt 900 ]]; do
		sleep 2
		waited=$((waited + 1))
	done
	if [[ ! -f "$marker" ]]; then
		_warn "cariddi did not finish within 30m, skipping dalfox/sqlmap"
		return 0
	fi

	if [[ -s "$urls" ]]; then
		run_log dalfox "XSS scan (dalfox)" "cat '$urls' | dalfox pipe --delay 500 --rate-limit 20"
	else
		printf 'no urls discovered, skipping dalfox\n'
	fi

	if [[ -s "$params" ]]; then
		run_log sqlmap "SQL injection (sqlmap)" "sqlmap -m '$params' --batch --smart --level=2 --risk=1"
	else
		printf 'no parameterized urls found, skipping sqlmap\n'
	fi
}

# Crawl the site: every URL lands in urls.txt, parameterized ones additionally
# in param_urls.txt; .cariddi_done unblocks the web-audit pane.
pane_cariddi() {
	run_log cariddi "Crawl (cariddi)" "printf '%s\n' '$URL' | cariddi -plain"

	# The pty turns newlines into CRLF; strip the CR before feeding the URLs
	# to dalfox/sqlmap.
	grep -E '^https?://' "$LOGDIR/cariddi.log" | tr -d '\r' >"$LOGDIR/urls.txt"
	grep -E '[?=]' "$LOGDIR/urls.txt" >"$LOGDIR/param_urls.txt"
	touch "$LOGDIR/.cariddi_done"
}

# Directory & file discovery.
pane_dirsearch() {
	run_log dirsearch "Directory discovery (dirsearch)" "dirsearch -u '$URL'"
}

# tmux panes re-enter this script with SITECHECK_PANE set (see set_pane_env).
pane_dispatch() {
	set +e # a failing check must never close its pane
	parse_target "${SITECHECK_TARGET:?sitecheck: SITECHECK_TARGET is unset}"
	LOGDIR="${SITECHECK_LOGDIR:?sitecheck: SITECHECK_LOGDIR is unset}"

	local fn="pane_${SITECHECK_PANE}"
	if declare -F "$fn" >/dev/null; then
		"$fn"
	else
		printf 'sitecheck: unknown pane: %s\n' "$SITECHECK_PANE"
	fi

	# Drop into an interactive shell so the output stays readable, without
	# leaking the dispatch variables into it. $SHELL (bash-interactive on
	# NixOS) is preferred: the wrapper's PATH starts with plain pkgs.bash,
	# which lacks readline/progcomp.
	unset SITECHECK_PANE SITECHECK_TARGET SITECHECK_LOGDIR
	exec "${SHELL:-bash}"
}

# ---------------------------------------------------------------------------
# Session plumbing
# ---------------------------------------------------------------------------

# Build the environment every pane needs to re-enter this script. PATH is
# passed along so panes see the full runtime deps regardless of what the tmux
# server was started with.
set_pane_env() {
	PANE_ENV=(
		-e "SITECHECK_PANE=$1"
		-e "SITECHECK_TARGET=$TARGET"
		-e "SITECHECK_LOGDIR=$LOGDIR"
		-e "PATH=$PATH"
	)
}

attach_session() {
	if [[ -n "${TMUX:-}" ]]; then
		tmux switch-client -t "$SESSION"
	else
		tmux attach-session -t "$SESSION"
	fi
}

# Default mode: one 'overview' window, baseline on top, fast checks below.
create_overview() {
	set_pane_env baseline
	tmux new-session -d -s "$SESSION" -n overview -c "$LOGDIR" "${PANE_ENV[@]}" "$SELF"

	set_pane_env basic_scan
	tmux split-window -v -t "$SESSION:overview" -c "$LOGDIR" "${PANE_ENV[@]}" "$SELF"
}

# Deep mode: 'recon' (baseline + deep port scan + live trace) and 'web-audit'
# (crawl, XSS, SQLi, directory discovery).
create_deep() {
	local pane_top

	set_pane_env baseline
	pane_top=$(tmux new-session -d -s "$SESSION" -n recon -c "$LOGDIR" -P -F '#{pane_id}' "${PANE_ENV[@]}" "$SELF")

	set_pane_env trace
	tmux split-window -v -t "$SESSION:recon" -c "$LOGDIR" "${PANE_ENV[@]}" "$SELF"

	set_pane_env service_scan
	tmux split-window -h -t "$pane_top" -c "$LOGDIR" "${PANE_ENV[@]}" "$SELF"

	set_pane_env web_audit
	tmux new-window -d -t "$SESSION" -n web-audit -c "$LOGDIR" "${PANE_ENV[@]}" "$SELF"

	set_pane_env cariddi
	tmux split-window -v -t "$SESSION:web-audit" -c "$LOGDIR" "${PANE_ENV[@]}" "$SELF"

	set_pane_env dirsearch
	tmux split-window -h -t "$SESSION:web-audit" -c "$LOGDIR" "${PANE_ENV[@]}" "$SELF"

	tmux select-window -t "$SESSION:recon"
}

main() {
	TARGET="$argc_target"
	local deep="${argc_deep_search:-}"

	parse_target "$TARGET"
	SESSION="sitecheck__${DOMAIN//[.:]/_}"

	# A live session is reused as-is, without recreating its windows.
	if tmux has-session -t "$SESSION" 2>/dev/null; then
		attach_session
		return 0
	fi

	LOGDIR="${XDG_DATA_HOME:-$HOME/.local/share}/sitecheck/$DOMAIN/$(date +%Y-%m-%d_%H-%M-%S)"
	mkdir -p "$LOGDIR"

	if [[ -n "$deep" ]]; then
		create_deep
	else
		create_overview
	fi

	attach_session
}

# tmux panes re-enter this script with SITECHECK_PANE set.
if [[ -n "${SITECHECK_PANE:-}" ]]; then
	pane_dispatch
fi

eval "$(argc --argc-eval "$0" "$@")"
