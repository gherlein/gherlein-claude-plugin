#!/usr/bin/env bash
# Checks the gherlein plugin's one remaining dependency and prints setup steps.
#
#   claude-security  RECOMMENDED -- build-autonomous Phase D runs claude-security:scan
#                                   when present; without it that step falls back
#                                   to a manual security-rules review.
#
# superpowers used to be a hard prerequisite. It was dropped in v1.14.0: the
# skills that depended on it moved to gherlein-bare-skills, so this plugin no
# longer needs it, and the check misreported it as missing when it was enabled
# some way other than installed_plugins.json.
#
# A recommendation never fails the preflight, so this script always exits 0.
#
# This script is the single source of truth for the check AND the install
# command. The SessionStart hook (session-preflight.sh) and `make test-preflight`
# both run it; keep the command text here only so the two never drift.
set -u

installed="$HOME/.claude/plugins/installed_plugins.json"

if grep -q '"claude-security@' "$installed" 2>/dev/null; then
  echo "claude-security: installed"
else
  echo "claude-security: RECOMMENDED (not installed) -- build-autonomous Phase D"
  echo "  uses its adversarial scan; without it that step falls back to a manual"
  echo "  security-rules review. To enable it, run, then /reload-plugins:"
  echo "  /plugin install claude-security@claude-plugins-official"
fi
