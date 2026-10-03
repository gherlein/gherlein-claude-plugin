#!/usr/bin/env bash
# SessionStart hook for the gherlein plugin.
#
# Runs the prerequisite preflight and, ONLY when something needs action, surfaces
# a note to the user and injects context so the assistant relays the exact install
# steps. Stays completely silent when the hard prerequisite is present and nothing
# recommended is missing. It NEVER blocks the session (no `continue:false`) -- the
# plugin's self-contained skills still work on a host where nothing else is installed.
#
# Single source of truth for the checks and the install commands is preflight.sh;
# this hook only decides WHEN to surface that output and wraps it as SessionStart
# JSON. Keep command text in preflight.sh, not here.
set -u

PLUGIN_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PREFLIGHT="$PLUGIN_ROOT/hooks/preflight.sh"

# No preflight to run against => nothing to say.
[ -r "$PREFLIGHT" ] || exit 0

# Capture output regardless of preflight's exit code (nonzero = a hard prereq is
# missing; we still want its printed guidance).
out="$(bash "$PREFLIGHT" 2>/dev/null)"

# Surface only when the preflight flagged a MISSING hard prerequisite or a
# RECOMMENDED-but-absent one. Otherwise say nothing at all.
printf '%s\n' "$out" | grep -Eq 'MISSING|RECOMMENDED' || exit 0

# Escape for embedding in a JSON string: backslash, double-quote, then fold real
# newlines to \n. Depends only on bash/grep/sed (no jq), so it runs on any host.
json_escape() {
    printf '%s' "$1" \
        | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' \
        | sed ':a;N;$!ba;s/\n/\\n/g'
}

msg="gherlein plugin prerequisite check:
$out"

ctx="A gherlein SessionStart preflight ran and found items that need attention. Relay the status below to the user and, for any item marked MISSING or RECOMMENDED, give them the exact install command shown. Do NOT run the install commands yourself -- a plugin cannot be self-installed; the user must run them.

$out"

printf '{"systemMessage":"%s","hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":"%s"}}\n' \
    "$(json_escape "$msg")" "$(json_escape "$ctx")"
