# gherlein-claude-plugin

A Claude Code plugin that checks, at session start, that the plugins the
engineering skills depend on (Superpowers, Claude Security) are installed.

The skills themselves no longer ship here. They moved to
[gherlein-bare-skills](https://github.com/gherlein/gherlein-bare-skills) as plain,
agent-neutral skill directories (no `gherlein:` prefix), mirrored into each
agent's skills folder with skills-mapper (`sm sync`).

Disclaimer: This works for me — that's the entire guarantee. Built with AI
in the loop, so check your own biases before you love it or hate it on
principle. Use at your own risk, fork freely, and don't @ me when it
explodes. (But do drop me a note if it helps — pay it forward.)

## Install

This repo is its own marketplace — the `gherlein-marketplace` catalog lives in
`.claude-plugin/marketplace.json` right here. Add the repo as a marketplace
once, then install:

```
/plugin marketplace add gherlein/gherlein-claude-plugin
/plugin install gherlein@gherlein-marketplace
/reload-plugins
```

### Prerequisites: dependency plugins

This plugin builds on other plugins rather than duplicating them.
`build-autonomous` opens with a **preflight** that reads
`~/.claude/plugins/installed_plugins.json` and checks both:

**Superpowers — required.** The plugin builds on the
[Superpowers](https://github.com/obra/superpowers) pipeline; several skills
reference `superpowers:*` explicitly (planning, execution, TDD, systematic
debugging, code review), and `build-autonomous` **stops** with install
instructions if it is absent.

```
/plugin marketplace add anthropics/claude-plugins-official
/plugin install superpowers@claude-plugins-official
/reload-plugins
```

**Claude Security — recommended.** When the `claude-security` plugin is present,
`build-autonomous`'s Phase D security review runs its `claude-security:scan`
adversarial multi-agent pipeline instead of a manual security-rules pass. If it is
absent, the preflight **warns** and the review falls back to the manual pass — the
build still runs.

```
/plugin install claude-security@claude-plugins-official
/reload-plugins
```

The lighter skills (`engineering-principles`, `test-as-guardrails`, `spec-driven`)
work on their own; they only *hand off* to these plugins when present, so they
degrade gracefully without them.

## Updating

The marketplace listing tracks this repo directly, so refreshing it pulls the
latest published skills. To update an already-installed copy:

```
/plugin marketplace update gherlein-marketplace
/plugin update gherlein@gherlein-marketplace
/reload-plugins
```

`marketplace update` re-fetches the catalog and skills; `plugin update`
re-resolves `gherlein` to the refreshed content; `reload-plugins` reloads the
skills into your current session without a restart.

## Skills

All skills moved to
[gherlein-bare-skills](https://github.com/gherlein/gherlein-bare-skills). Invoke
them by their plain name, for example `/refactoring` instead of
`/gherlein:refactoring`.

## For maintainers

These steps publish updates to the plugin; they are not needed to install it.

This repo is self-hosting: its `.claude-plugin/marketplace.json` lists the plugin
with a local `"source": "./"`, so there is no separate marketplace repo to keep
in sync. Tagging and pushing this repo **is** the release. The `make release`
target automates it.

### Releasing

Authoring a release is two hand edits; publishing it is one command.

```bash
# 1. Add or edit skills under skills/<name>/SKILL.md

# 2. Bump "version" in .claude-plugin/plugin.json and add a matching
#    "## vX.Y.Z" entry to the top of CHANGELOG.md

# 3. Commit on main (make release requires a clean working tree)
make check                          # validate skill dependency references
git commit -am "Release vX.Y.Z: <summary>"

# 4. Publish in one step: tag vX.Y.Z and push main + tag
make release
```

`make release` reads the version straight from `plugin.json` (the single source
of truth) and preflights before touching anything: on `main`, clean tree, valid
semver, a matching `## vX.Y.Z` CHANGELOG entry, and the tag not already taken. It
then tags the release and pushes `main` and the tag.

`make release` finishes by printing the client-side steps it cannot run —
refresh an installed copy with:

```
/plugin marketplace update gherlein-marketplace
/plugin update gherlein@gherlein-marketplace
```

then restart the session (or `/reload-plugins`). Note `/plugin update`, not
`install` — a plain install will not upgrade an already-installed plugin.

Other Makefile targets: `make` (or `make help`) lists everything; `make check`
(also `make build` / `make test` / `make run-tests`) runs the self-containment
validation; `make clean` removes build scratch.

Each shipped skill may reference only **declared** plugin namespaces — its own
`gherlein:` and the `superpowers:` dependency. A reference to any other plugin
namespace is an undeclared dependency and fails validation.
`scripts/check-self-contained.sh` enforces this — `make release` runs it as a
preflight, and a GitHub Actions workflow fails the build on any violation. To add
a new dependency, append its namespace to the script's allow-list *and* document
it here plus preflight it in the skill that needs it (as `build-autonomous` does
for Superpowers).

## Credits

This plugin no longer ships any skills derived from the **Superpowers** project by
Jesse Vincent (https://github.com/obra/superpowers); the previously-vendored
derivatives were removed in favor of installing Superpowers directly.
`build-autonomous` orchestrates the Superpowers pipeline and expects that plugin to
be installed. A pristine upstream snapshot remains vendored at `vendor/superpowers/`
(pinned in `vendor/superpowers/PINNED_AT.txt`) as the attribution baseline and diff
target, used under the MIT License and Copyright (c) 2025 Jesse Vincent. See
[`NOTICE.md`](NOTICE.md) for the full attribution.

All skills in this plugin are original works Copyright (c) 2026 Greg Herlein. This
project is MIT-licensed; see [`LICENSE`](LICENSE).
