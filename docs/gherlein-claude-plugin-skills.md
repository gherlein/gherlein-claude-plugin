# gherlein-claude-plugin — Contents Summary

**Plugin:** `gherlein` (v1.14.0) — Greg Herlein
**Repo:** https://github.com/gherlein/gherlein-claude-plugin (MIT)
**Marketplace:** `gherlein-marketplace` (self-hosted in this repo's `.claude-plugin/marketplace.json`)

## What the plugin ships

The plugin ships **no skills**. Since v1.13.0 its only content is a SessionStart
hook that checks for a recommended dependency plugin.

| Component | Path | Purpose |
|-----------|------|---------|
| SessionStart hook | `hooks/hooks.json` -> `hooks/session-preflight.sh` | Runs on `startup`, `clear`, and `compact`. Silent when nothing is missing; otherwise emits non-blocking SessionStart JSON so the assistant relays the install command. Never sets `continue: false`. |
| Preflight | `hooks/preflight.sh` | Single source of truth for the checks and install commands. Reads `~/.claude/plugins/installed_plugins.json`. Always exits 0. |

### Dependencies checked

| Plugin | Level | Behavior when absent |
|--------|-------|----------------------|
| `claude-security@claude-plugins-official` | Recommended | Preflight prints `claude-security: RECOMMENDED` with the install command; the session continues. |

Superpowers is **not** checked. It was a required dependency through v1.13.0 and
was dropped deliberately in v1.14.0.

```mermaid
sequenceDiagram
    participant CC as Claude Code
    participant Hook as session-preflight.sh
    participant Pre as preflight.sh
    participant IP as installed_plugins.json
    CC->>Hook: SessionStart (startup / clear / compact)
    Hook->>Pre: run
    Pre->>IP: grep "claude-security@"
    IP-->>Pre: present / absent
    Pre-->>Hook: status lines (exit 0)
    alt nothing flagged
        Hook-->>CC: no output
    else RECOMMENDED or MISSING flagged
        Hook-->>CC: systemMessage + additionalContext JSON
    end
```

## Where the skills went

All skills moved to
[gherlein-bare-skills](https://github.com/gherlein/gherlein-bare-skills) as plain,
agent-neutral skill directories (no `gherlein:` prefix), mirrored into each
agent's skills folder with skills-mapper (`sm sync`). Invoke them by plain name,
for example `/refactoring` instead of `/gherlein:refactoring`. That repo's README
is the current skill catalog.

## Validation

`make test` (also `make run-tests`) runs:

| Target | Checks |
|--------|--------|
| `check` | `scripts/check-self-contained.sh`: skills may reference only the `gherlein:` and `claude-security:` namespaces. With no `skills/` directory this passes trivially. |
| `check-references` | Every `$CLAUDE_PLUGIN_ROOT/...` reference in a skill resolves. |
| `test-preflight` | With a synthetic `HOME`: passes with nothing installed, recommends claude-security, never mentions superpowers; reports `installed` when claude-security is present. |
| `test-hook` | Silent when claude-security is present; valid non-blocking SessionStart JSON when it is absent. |

## Attribution

A pristine upstream snapshot of [Superpowers](https://github.com/obra/superpowers)
remains vendored at `vendor/superpowers/` for attribution only; it is not shipped
as active skills. See `NOTICE.md`.
