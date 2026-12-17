#!/usr/bin/env bash
# Verifies gherlein plugin prerequisites and prints setup steps for anything
# absent. claude-security is a SOFT recommendation: absent warns but never fails
# the preflight, so this script always exits 0.
#
# This is the plugin's one declared dependency (see
# scripts/check-self-contained.sh):
#   claude-security  RECOMMENDED -- build-autonomous Phase D runs claude-security:scan
#                                   when present; without it that step falls back
#                                   to a manual security-rules review.
#
# Superpowers was a hard prerequisite through v1.13.0 and was dropped
# deliberately; do not reintroduce a check for it here.
#
# This script is the single source of truth for the checks AND the install
# commands. The SessionStart hook (session-preflight.sh) and `make test-preflight`
# both run it; keep the command text here only so the two never drift.
set -u

installed="$HOME/.claude/plugins/installed_plugins.json"
sec_ok=1
grep -q '"claude-security@' "$installed" 2>/dev/null || sec_ok=0

if [ "$sec_ok" -eq 1 ]; then
  echo "claude-security: installed"
else
  echo "claude-security: RECOMMENDED (not installed) -- build-autonomous Phase D"
  echo "  uses its adversarial scan; without it that step falls back to a manual"
  echo "  security-rules review. To enable it, run, then /reload-plugins:"
  echo "  /plugin install claude-security@claude-plugins-official"
fi
