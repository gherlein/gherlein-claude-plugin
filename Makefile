# Makefile for the gherlein Claude Code plugin.
#
# This is a skills plugin -- there is no compiled artifact. "build" and "test"
# therefore mean "validate the shippable skills", and the headline target is
# `release`, which tags the current version and pushes it so users receive it.
#
# This repo is self-hosting: its own .claude-plugin/marketplace.json lists the
# plugin with a local "./" source, so there is no separate marketplace repo to
# update -- tagging and pushing this repo IS the release.

SHELL       := bash
.SHELLFLAGS := -eu -o pipefail -c
.ONESHELL:
.DEFAULT_GOAL := help

# --- configuration -----------------------------------------------------------

MAIN_BRANCH := main
PLUGIN_JSON := .claude-plugin/plugin.json
MKT_JSON    := .claude-plugin/marketplace.json
PREFLIGHT   := hooks/preflight.sh
HOOK        := hooks/session-preflight.sh

# Version is read straight from plugin.json -- the single source of truth. A
# release is authored by bumping plugin.json + CHANGELOG.md; `release` never
# invents a version, it only publishes the one that is already committed.
VERSION := $(shell jq -r .version $(PLUGIN_JSON) 2>/dev/null)
TAG     := v$(VERSION)

# Name of this plugin as it appears in marketplace.json (.plugins[].name).
PLUGIN_NAME := gherlein

# Name of the marketplace itself (marketplace.json .name) -- the handle the
# /plugin client uses to refer to this self-hosted marketplace.
MKT_NAME := $(shell jq -r .name $(MKT_JSON) 2>/dev/null)

.PHONY: help build test run-tests check check-references test-preflight test-hook \
        clean release version update install-local uninstall-local

# --- help --------------------------------------------------------------------

help: ## Show this help
	@printf 'gherlein plugin -- version %s\n\n' "$(VERSION)"
	@printf 'Targets:\n'
	@grep -hE '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) \
	  | awk 'BEGIN {FS = ":.*?## "} {printf "  \033[36m%-16s\033[0m %s\n", $$1, $$2}'

# --- validation (build/test surface) -----------------------------------------

check: ## Validate skills reference only declared namespaces (gherlein:, superpowers:, claude-security:)
	@scripts/check-self-contained.sh

# A skill citing $CLAUDE_PLUGIN_ROOT/... for a file that does not exist fails
# silently at runtime: the agent is told to read something that isn't there.
# Nothing references it today; this guards against a future skill that does.
check-references: ## Verify every $$CLAUDE_PLUGIN_ROOT reference in skills resolves
	@fail=0
	while read -r ref; do
	  [ -z "$$ref" ] && continue
	  target="$${ref#CLAUDE_PLUGIN_ROOT/}"
	  if [ -e "$$target" ]; then
	    echo "  OK      $$ref"
	  else
	    echo "  MISSING $$ref"; fail=1
	  fi
	done < <(grep -rho 'CLAUDE_PLUGIN_ROOT/[A-Za-z0-9/._-]*' skills/*/SKILL.md 2>/dev/null | sed 's/[.,)]*$$//' | sort -u)
	[ "$$fail" -eq 0 ] && echo "check-references: PASS" || { echo "check-references: FAIL"; exit 1; }

# Exercises both branches of the prerequisite preflight with a synthetic HOME so
# the result never depends on what the developer running it happens to have
# installed. superpowers is the hard gate (must fail the preflight when absent);
# claude-security is a soft recommendation (must warn but pass).
test-preflight: ## Preflight: hard-gate fails when superpowers absent, recommendation stays soft
	@tmp=$$(mktemp -d); trap 'rm -rf "$$tmp"' EXIT
	mkdir -p "$$tmp/none/.claude/plugins" "$$tmp/sp/.claude/plugins" "$$tmp/both/.claude/plugins"
	printf '{"plugins":{}}' > "$$tmp/none/.claude/plugins/installed_plugins.json"
	printf '{"plugins":{"superpowers@x":[]}}' > "$$tmp/sp/.claude/plugins/installed_plugins.json"
	printf '{"plugins":{"superpowers@x":[],"claude-security@x":[]}}' > "$$tmp/both/.claude/plugins/installed_plugins.json"
	if HOME="$$tmp/none" bash "$(PREFLIGHT)" >"$$tmp/o" 2>&1; then
	  echo "test-preflight: FAIL -- must exit nonzero when superpowers is absent"; cat "$$tmp/o"; exit 1
	fi
	grep -q 'superpowers: MISSING' "$$tmp/o" || { echo "test-preflight: FAIL -- no superpowers MISSING line"; cat "$$tmp/o"; exit 1; }
	echo "  OK  fails when the required plugin (superpowers) is missing"
	HOME="$$tmp/sp" bash "$(PREFLIGHT)" >"$$tmp/s" 2>&1 \
	  || { echo "test-preflight: FAIL -- superpowers alone must satisfy the hard gate"; cat "$$tmp/s"; exit 1; }
	grep -q 'claude-security: RECOMMENDED' "$$tmp/s" || { echo "test-preflight: FAIL -- missing recommendation not surfaced"; cat "$$tmp/s"; exit 1; }
	echo "  OK  passes on superpowers alone; recommends claude-security without failing"
	HOME="$$tmp/both" bash "$(PREFLIGHT)" >"$$tmp/b" 2>&1 \
	  || { echo "test-preflight: FAIL -- both prerequisites present must pass"; cat "$$tmp/b"; exit 1; }
	grep -q 'claude-security: installed' "$$tmp/b" || { echo "test-preflight: FAIL -- installed recommendation not reported"; cat "$$tmp/b"; exit 1; }
	echo "  OK  clean pass when both are installed"
	echo "test-preflight: PASS"

# The SessionStart hook must stay silent when prerequisites are present and emit
# valid, non-blocking SessionStart JSON when something is missing.
test-hook: ## SessionStart hook: silent when satisfied, valid non-blocking JSON when not
	@tmp=$$(mktemp -d); trap 'rm -rf "$$tmp"' EXIT
	mkdir -p "$$tmp/present/.claude/plugins" "$$tmp/absent/.claude/plugins"
	printf '{"plugins":{"superpowers@x":[],"claude-security@x":[]}}' > "$$tmp/present/.claude/plugins/installed_plugins.json"
	printf '{"plugins":{}}' > "$$tmp/absent/.claude/plugins/installed_plugins.json"
	out=$$(HOME="$$tmp/present" bash "$(HOOK)" || true)
	if [ -n "$$out" ]; then echo "test-hook: FAIL -- must stay silent when prerequisites are present"; echo "$$out"; exit 1; fi
	echo "  OK  silent when prerequisites present"
	out=$$(HOME="$$tmp/absent" bash "$(HOOK)" || true)
	if [ -z "$$out" ]; then echo "test-hook: FAIL -- must speak up when prerequisites are missing"; exit 1; fi
	printf '%s' "$$out" | jq -e '.hookSpecificOutput.hookEventName == "SessionStart" and (.systemMessage | length > 0) and (has("continue") | not)' >/dev/null \
	  || { echo "test-hook: FAIL -- invalid or blocking SessionStart JSON"; echo "$$out"; exit 1; }
	echo "  OK  valid non-blocking SessionStart JSON when prerequisites missing"
	echo "test-hook: PASS"

build: check check-references ## Validate the plugin is shippable

test: check check-references test-preflight test-hook ## Run all validation checks

run-tests: test ## Run all validation checks (alias for test)

version: ## Print the shipped plugin version
	@printf '%s\n' "$(VERSION)"

clean: ## Remove build scratch (bin/)
	@rm -rf bin

# --- release -----------------------------------------------------------------

release: test ## Tag plugin.json's version and push it (self-hosting marketplace)
	@printf '==> Preparing release %s\n' "$(TAG)"

	# ----- preflight: version -----
	if [ -z "$(VERSION)" ] || [ "$(VERSION)" = "null" ]; then
	  echo "ERROR: could not read version from $(PLUGIN_JSON) (is jq installed?)" >&2; exit 1
	fi
	if ! printf '%s' "$(VERSION)" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$$'; then
	  echo "ERROR: version '$(VERSION)' is not semver (X.Y.Z)" >&2; exit 1
	fi

	# ----- preflight: repo state -----
	branch="$$(git rev-parse --abbrev-ref HEAD)"
	if [ "$$branch" != "$(MAIN_BRANCH)" ]; then
	  echo "ERROR: on branch '$$branch', expected '$(MAIN_BRANCH)'" >&2; exit 1
	fi
	if [ -n "$$(git status --porcelain)" ]; then
	  echo "ERROR: working tree is not clean -- commit or stash first" >&2; exit 1
	fi
	if ! head -n 20 CHANGELOG.md | grep -qx "## $(TAG)"; then
	  echo "ERROR: CHANGELOG.md has no '## $(TAG)' entry near the top" >&2; exit 1
	fi

	# ----- preflight: tag must not collide with a different commit -----
	head_sha="$$(git rev-parse HEAD)"
	if git rev-parse -q --verify "refs/tags/$(TAG)" >/dev/null; then
	  if [ "$$(git rev-list -n1 $(TAG))" != "$$head_sha" ]; then
	    echo "ERROR: tag $(TAG) already exists but does not point at HEAD" >&2; exit 1
	  fi
	  echo "note: tag $(TAG) already exists at HEAD -- reusing"
	fi

	# ----- tag + push -----
	if ! git rev-parse -q --verify "refs/tags/$(TAG)" >/dev/null; then
	  echo "==> git tag -a $(TAG)"
	  git tag -a "$(TAG)" -m "Release $(TAG)"
	fi
	echo "==> git push origin $(MAIN_BRANCH) $(TAG)"
	git push origin "$(MAIN_BRANCH)"
	git push origin "$(TAG)"

	# ----- done: hand off the client-side steps make cannot run -----
	mkt_name="$$(jq -r .name "$(MKT_JSON)")"
	printf '\n'
	printf '=== %s published ===\n' "$(TAG)"
	printf 'Tag is live and the marketplace listing tracks this repo. Finish in the client:\n\n'
	printf '  /plugin marketplace update %s\n' "$$mkt_name"
	printf '  /plugin update %s@%s\n' "$(PLUGIN_NAME)" "$$mkt_name"
	printf '  (restart the session so the plugin reloads)\n\n'
	printf 'Then verify the new content landed, e.g.:\n'
	printf '  grep -rc "gofi ips" ~/.claude/plugins/cache/%s/%s/%s/skills/\n' "$$mkt_name" "$(PLUGIN_NAME)" "$(VERSION)"

# --- local lifecycle ---------------------------------------------------------

# Pull the PUBLISHED plugin from origin onto this host. `marketplace update` is
# the git pull (of Claude Code's own clone, not this working tree); `plugin
# update` copies the new version into the runtime cache. It fetches origin, so a
# change must be committed and pushed first -- this does nothing for uncommitted
# work in this tree. Restart the session (or /reload-plugins) afterward.
update: ## Pull the published plugin from origin onto THIS host
	@printf '==> Updating %s from origin\n' "$(PLUGIN_NAME)"
	claude plugin marketplace update $(MKT_NAME)
	claude plugin update $(PLUGIN_NAME)@$(MKT_NAME)
	printf '\nUpdated. Restart the session or run /reload-plugins so the new skills register.\n'

install-local: ## Print the /plugin commands to test this working tree
	@printf 'Test this working tree inside Claude Code (fresh session is best):\n\n'
	printf '  /plugin marketplace add %s\n' "$$(pwd)"
	printf '  /plugin install %s@%s\n' "$(PLUGIN_NAME)" "$(MKT_NAME)"
	printf '  /plugin\n'
	printf '  /%s:engineering-principles\n\n' "$(PLUGIN_NAME)"
	printf 'Clean up with: make uninstall-local\n'

uninstall-local: ## Print the /plugin commands to remove the local test install
	@printf '  /plugin uninstall %s@%s\n' "$(PLUGIN_NAME)" "$(MKT_NAME)"
	printf '  /plugin marketplace remove %s\n' "$(MKT_NAME)"
