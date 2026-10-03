#!/usr/bin/env bash
# Verifies gherlein plugin prerequisites. Prints setup steps and exits 1 when a
# HARD prerequisite (superpowers) is missing. claude-security is a SOFT
# recommendation: absent warns but does not fail the preflight.
#
# These are the plugin's two declared dependencies (see
# scripts/check-self-contained.sh, and build-autonomous Phase 0):
#   superpowers      REQUIRED    -- build-autonomous conducts the Superpowers
#                                   pipeline and several skills defer to it
#                                   (brainstorming, TDD, systematic-debugging, ...).
#   claude-security  RECOMMENDED -- build-autonomous Phase D runs claude-security:scan
#                                   when present; without it that step falls back
#                                   to a manual security-rules review.
#
# This script is the single source of truth for the checks AND the install
# commands. The SessionStart hook (session-preflight.sh) and `make test-preflight`
# both run it; keep the command text here only so the two never drift.
set -u

installed="$HOME/.claude/plugins/installed_plugins.json"
sp_ok=1; sec_ok=1
grep -q '"superpowers@'     "$installed" 2>/dev/null || sp_ok=0
grep -q '"claude-security@' "$installed" 2>/dev/null || sec_ok=0

if [ "$sp_ok" -eq 1 ]; then
  echo "superpowers: installed"
else
  echo "superpowers: MISSING -- required. Run, then /reload-plugins:"
  echo "  /plugin marketplace add anthropics/claude-plugins-official"
  echo "  /plugin install superpowers@claude-plugins-official"
fi

if [ "$sec_ok" -eq 1 ]; then
  echo "claude-security: installed"
else
  echo "claude-security: RECOMMENDED (not installed) -- build-autonomous Phase D"
  echo "  uses its adversarial scan; without it that step falls back to a manual"
  echo "  security-rules review. To enable it, run, then /reload-plugins:"
  echo "  /plugin install claude-security@claude-plugins-official"
fi

# superpowers is the only hard gate; a missing recommendation must not fail.
[ "$sp_ok" -eq 1 ] || exit 1
