---
name: unifi-fixed-hosts
description: Use when the user wants to read, add, or delete fixed IP (DHCP reservation) assignments on a UniFi/UDM controller, manage local DNS records, look up detected or known device MAC addresses, inspect network/subnet/DHCP-pool info, or capture/apply a site profile. Covers the single `gofi` CLI (subcommands ips, clients, users, network, dns, profile, config) from github.com/emergingrobotics/gofi. Replaces the deprecated gofips/gofimac/gofinet tools.
---

# Managing UniFi Fixed Hosts with the `gofi` CLI

## Overview

`gofi` is a single CLI from [github.com/emergingrobotics/gofi](https://github.com/emergingrobotics/gofi) for managing fixed IP assignments (DHCP reservations), local DNS, and related state on a UniFi controller / UDM Pro (local or through the api.ui.com cloud connector). It makes a site's addressing, DNS names, networks, and known clients reproducible from a file rather than from click history in the UniFi app.

> **Deprecated predecessors.** The separate `gofips`, `gofimac`, and `gofinet` binaries are gone. Use `gofi <subcommand>` instead. If you see those older commands referenced anywhere, treat them as obsolete.

`gofi` is organized into subcommands:

| Subcommand | Purpose | Replaces |
|------------|---------|----------|
| `ips` | Fixed IP + DNS reservations (ISC DHCP `host {}` format) | `gofips` |
| `clients` | Currently-connected stations + offline OUI vendor lookup | `gofimac` (live side) |
| `users` | Known-client identity records (persistent, connected or not) | `gofimac --gone/--since` |
| `network` | Networks (VLANs): subnet, DHCP pool, DNS servers (read-only) | `gofinet` |
| `dns` | Local DNS records, independent of fixed-IP reservations | (new) |
| `profile` | Capture networks + WLANs + fixed IPs as JSON, apply one back | (new) |
| `config` | gofi's own local config file (named targets, output pref) | (new) |

Each fixed-IP host declaration is a **paired write**: a static bind on the user record *and* a DNS A record for the hostname. `gofi ips` keeps the two in step; `gofi dns` exists for the case where only the DNS side should move.

Core workflow to change reservations safely: **`gofi network list` to see the safe (non-pool) address range → `gofi ips export` to a file → edit the file → `gofi ips import --dry-run` to preview → user reviews the file and approves → `gofi ips import` to apply.**

## Prerequisites & Authentication

`gofi` resolves connection details from flags, environment variables, and an optional config file. Secrets never belong in the config file: a password or API key comes from the environment, from a command the config names, or from an interactive prompt — **in that order**.

### Local mode (direct to the controller)

```bash
export UNIFI_CONTROLLER_IP=192.168.1.1   # or pass -H / --host
export UNIFI_USERNAME=admin
export UNIFI_PASSWORD=your-password
```

`--secure` enforces TLS certificate verification and **applies only in local mode**. It is off by default (a stock UDM's self-signed cert is accepted). Only pass `--secure` if the controller has a verifiable cert — passing it against a self-signed cert will fail.

### Connector mode (through api.ui.com)

```bash
export UNIFI_CONSOLE_ID=your-console-id
export UNIFI_API_KEY=your-api-key
```

### Other environment variables

| Variable | Purpose |
|----------|---------|
| `UNIFI_DNS_DOMAIN` | Default DNS suffix for record keys (same as `--dns-domain`) |
| `GOFI_CONFIG` | Path to the config file (overrides the default location) |

If no credentials are available (env vars unset, no config), ask the user for the controller host and credentials — do not guess.

### Config file (optional)

`gofi config` manages a local TOML file at `~/.config/gofi/config.toml` (shown by `gofi config show`). It holds **named targets** and an output preference — never secrets. Create a starter with `gofi config init`.

```toml
default = "home"            # which target --target defaults to
output  = "text"            # "text" or "json"; overridden by --output

[targets.home]              # local mode
host             = "192.168.1.1"
site             = "default"
# password_command = "pass show unifi/home"   # command that prints the password

# [targets.cloud]           # connector mode
# site            = "default"
# console_id      = "your-console-id"
# api_key_command = "pass show unifi/cloud-key"
```

Select a configured target with `--target <name>`.

## Global Flags (all subcommands)

| Flag | Short | Purpose |
|------|-------|---------|
| `--host` | `-H` | Controller address (or `UNIFI_CONTROLLER_IP`) |
| `--port` | `-p` | Port (default: 443) |
| `--site` | `-S` | Site name (default: `default`) |
| `--secure` | | Enforce TLS cert verification (local mode only; default: accept self-signed) |
| `--target` | | Named controller+site from the config file |
| `--output` | | Output format: `text` (default) or `json` |

> **Output format changed.** The old per-tool `--json`/`-j` flag is gone. Use the global `--output json` instead (there is no short form).

## The Fixed-Hosts File Format (ISC DHCP)

`gofi ips export`, `ips list`, `ips import`, and `ips add` all speak standard ISC DHCP `host` blocks. This is the file the user edits:

```
# gofi fixed IP assignments

host myserver {
    hardware ethernet aa:bb:cc:dd:ee:01;
    fixed-address 192.168.1.10;
}

host printer {
    hardware ethernet aa:bb:cc:dd:ee:02;
    fixed-address 192.168.1.11;
}
```

Each block: `host <name>` + `hardware ethernet <MAC>;` + `fixed-address <IP>;`. Entries are sorted by IP on export.

## gofi network: Network / Subnet / DHCP Pool Info (read-only)

Before assigning a fixed IP, use `gofi network` to see each network's subnet and its **dynamic DHCP pool** — the range the controller hands out automatically. A static reservation should sit in the subnet but **outside** that pool to avoid collisions with dynamic leases.

```bash
gofi network list                        # all networks (text table)
gofi network list --output json          # JSON (use for parsing)
gofi network show <name>                 # one network in detail
```

`network` is **read-only** in the current release (a verified write endpoint does not yet exist). Choose a `fixed-address` inside the subnet but outside the DHCP pool range (and not the gateway).

Text columns: `NETWORK  VLAN  SUBNET  DHCP-POOL  LEASE  GATEWAY  DNS` (a field is `-` when not set; `DHCP-POOL` is `(disabled)` on WAN / VLAN-only networks).

### network JSON fields (`--output json`)

Array of network objects. Fields present depend on the network type:

- **Always:** `name`, `purpose` (`corporate`/`wan`/`guest`), `enabled` (bool), `dhcp_enabled` (bool).
- **When the network has L3 / DHCP:** `subnet` (CIDR), `dhcp_start`, `dhcp_stop`, `dhcp_lease` (seconds).
- **When the VLAN is tagged:** `vlan` (int).
- **When DNS servers are configured:** `dns` (array).

```bash
# safe-range inputs: subnet + pool bounds for every DHCP-enabled network
gofi network list --output json \
  | jq -r '.[] | select(.dhcp_enabled) | "\(.name): subnet \(.subnet) pool \(.dhcp_start)-\(.dhcp_stop)"'
```

## gofi ips: Reading Fixed Hosts

Both `export` and `list` emit every fixed-IP assignment to stdout in ISC DHCP format. Use `export` to snapshot to a file for editing; use `list` to view.

```bash
gofi ips export > hosts.conf
gofi ips list
```

The `--dns-domain <suffix>` flag sets the DNS suffix for record keys (or set `UNIFI_DNS_DOMAIN`). `ips export`/`list` always emit ISC DHCP text; `--output json` has no effect on them (to inspect reservations as JSON, use `gofi users list --output json`, where `use_fixed_ip`/`fixed_ip` carry the binding).

## gofi ips: Adding / Changing Fixed Hosts

**Preferred (bulk / file-based) workflow — edit then apply:**

```bash
gofi ips export > hosts.conf           # 1. read current state
# 2. edit hosts.conf: add/modify host {} blocks
gofi ips import hosts.conf --dry-run   # 3. preview
# 4. STOP: show the user the file + dry-run output; get explicit approval
gofi ips import hosts.conf             # 5. apply (only after approval)
```

`import` accepts a file argument or stdin (`cat hosts.conf | gofi ips import`). It validates all entries before applying and **skips unchanged entries**; add `--force` to reprocess entries even if unchanged (e.g. to repair drift).

> **REQUIRED — review gate before any mutating write.** `gofi ips import` (without `--dry-run`), `ips add`, `ips rm`, `ips clear`, `dns rm`, `users rm`, and `profile import` all mutate live network config. Before running a mutating command, you MUST:
> 1. Run it with `--dry-run` (where supported) and capture the output.
> 2. Show the user the full contents of any input file **and** the dry-run output.
> 3. Get the user's explicit confirmation to proceed.
>
> Do NOT run a mutating command on the user's behalf until they have reviewed and approved. This applies even when the change "seems obvious" or the user asked you to make the edit — asking to edit the file is not the same as approving the apply. If you cannot show the file and get approval, stop and ask.

**Single-host add** (no file needed) — by flags or as a declaration fragment:

```bash
gofi ips add --name nas --mac aa:bb:cc:dd:ee:01 --ip 192.168.1.13
gofi ips add 'host nas { hardware ethernet aa:bb:cc:dd:ee:01; fixed-address 192.168.1.13; }'
```

`ips add` takes `--force` to proceed past conflicts and `--dns-domain` for the record suffix. To *change* an existing reservation, edit its block and `gofi ips import`, or re-`add` with the same MAC/name.

## gofi ips: Deleting Fixed Hosts

Delete by name, MAC, or IP (choose **exactly one** selector):

```bash
gofi ips rm --name nas --dry-run        # preview first
gofi ips rm --mac aa:bb:cc:dd:ee:01
gofi ips rm --ip 192.168.1.13
```

| Flag | Purpose |
|------|---------|
| `--name` | Selector: hostname to remove |
| `--mac` | Selector: MAC address to remove |
| `--ip` | Selector: IP address to remove |
| `--keep-dns` | Do not delete the associated DNS record |
| `--force` | Proceed past an ambiguous match |
| `--dry-run` | Preview without applying |

Removing a block from `hosts.conf` and running `import` does **not** delete the reservation — `import` skips absent/unchanged entries. To remove a reservation, use `gofi ips rm`.

**Clear everything** — hard-gated by the tool itself:

```bash
gofi ips clear --dry-run                 # list what would be removed
gofi ips clear --force                   # prints the full list, then prompts
gofi ips clear --force --yes             # skips the prompt (still requires --force)
```

`--force` is mandatory (there is no bare invocation that wipes all reservations); `--yes` only skips the confirmation prompt and never substitutes for `--force`.

## gofi clients: Currently-Connected Stations

List stations connected right now, with manufacturer from gofi's own cached IEEE OUI database:

```bash
gofi clients list                        # all connected stations
gofi clients list --wifi                 # WiFi only (-w)
gofi clients list --wired                # wired only (-e)
gofi clients list --output json          # JSON (use for parsing)
```

Offline MAC → manufacturer lookup, without contacting the controller:

```bash
gofi clients vendor aa:bb:cc:dd:ee:01
```

To find a connected device's MAC, inspect JSON and match on hostname (or manufacturer), then read `mac`:

```bash
gofi clients list --output json | jq -r '.[] | select(.hostname=="garage-pi") | .mac'
```

### clients JSON fields (`--output json`)

Array of client objects.

- **Always:** `mac`, `ip`, `hostname`, `manufacturer`, `is_wired` (bool), `status` (`present`/`gone`), `rx_bytes`, `tx_bytes`, `uptime` (seconds), `first_seen`, `last_seen` (Unix epoch seconds).
- **Wired clients also:** `sw_mac` (uplink switch MAC), `sw_port` (switch port number).
- **WiFi clients also:** `essid`, `ap_mac`, `channel`, `radio`, `radio_proto`, `signal`, `noise`, `rssi`, `satisfaction`.

> `clients` reports **live** stations only. To find a device that is not currently online, use `gofi users` (below).

## gofi users: Known-Client Registry (including offline devices)

`users` reads the persistent known-client identity records — these outlive the connection and carry the fixed-IP relationship, so this is where to look for a device that is not connected right now (the capability the old `gofimac --gone/--since` covered).

```bash
gofi users list                          # all known clients
gofi users list --filter garage          # only entries containing a substring
gofi users list --output json            # JSON
gofi users rm --mac aa:bb:cc:dd:ee:01 --dry-run   # preview removal
gofi users rm --name old-laptop
```

`users rm` selects by `--mac` or `--name` and supports `--dry-run`. (Review gate applies.)

### users JSON fields (`--output json`)

Array of known-client records: `id`, `mac`, `name`, `hostname`, `network_id`, `use_fixed_ip` (bool), and `fixed_ip` (only when `use_fixed_ip` is true). Fields that are empty on a record are omitted.

## gofi dns: Local DNS Records

For the case where only the DNS side of a binding should move — correcting a stale record without touching a reservation something else still depends on.

```bash
gofi dns list                            # list records
gofi dns list --output json
gofi dns rm --name myserver --dry-run    # preview
gofi dns rm --ip 192.168.1.10
gofi dns rm --id <record-id>
gofi dns rm --name shared --force        # remove ALL records matching an identifier
```

`dns rm` selects by `--id`, `--name`, or `--ip`; `--force` allows an identifier that matches several records to remove them all. (Review gate applies.)

### dns JSON fields (`--output json`)

Array of record objects: `id`, `key` (the FQDN, e.g. `nas.example.lan`), `value` (the IP), `type` (e.g. `A`), `enabled` (bool).

## gofi profile: Capture / Apply a Site Profile

Capture a site's networks, WLANs, and fixed-IP reservations as JSON, and apply one back. It is deliberately narrower than a full site dump: devices, firewall, routing, and port profiles are never captured.

```bash
gofi profile export > site.json          # capture
gofi profile export --with-keys > site.json   # include WiFi passphrases in cleartext
gofi profile import site.json --dry-run  # preview
gofi profile import site.json            # apply (review gate applies)
```

`profile import` takes `--dns-domain` to override the profile's own network domain for fixed-IP hostnames. `--with-keys` writes WiFi passphrases in cleartext — treat the exported file as a secret and never commit it.

## End-to-End: Give a Detected Device a Fixed IP

1. Check the network's dynamic pool so you pick a safe address:
   ```bash
   gofi network list
   ```
   Choose a `fixed-address` inside the subnet but **outside** the DHCP pool range (and not the gateway).
2. Find the device's MAC (connected now → `clients`; otherwise → `users`):
   ```bash
   gofi clients list --output json       # or: gofi users list --output json
   ```
   Identify the target by hostname/manufacturer; note its MAC.
3. Snapshot current reservations:
   ```bash
   gofi ips export > hosts.conf
   ```
4. Add or edit the `host {}` block in `hosts.conf` with the MAC from step 2 and the safe `fixed-address` from step 1.
5. Preview:
   ```bash
   gofi ips import hosts.conf --dry-run
   ```
6. **Show the user `hosts.conf` and the dry-run output, and wait for explicit approval** (see the review gate above).
7. Apply only after approval:
   ```bash
   gofi ips import hosts.conf
   ```
   (Or, for one device, skip the file and use `gofi ips add` — the same review gate applies before applying.)

## Common Mistakes

- **Using `gofips` / `gofimac` / `gofinet`** — these separate binaries are deprecated and gone. Use `gofi ips`, `gofi clients` / `gofi users`, and `gofi network`.
- **Using `gofi` as a bare command for state** — `gofi` needs a subcommand (`ips`, `clients`, `users`, `network`, `dns`, `profile`, `config`).
- **Using `--json`** — that flag was removed. Use the global `--output json`.
- **Reserving inside the DHCP pool** — a `fixed-address` within the dynamic range can collide with a leased address. Run `gofi network list` first and pick an IP outside the pool (and not the gateway).
- **Expecting `import` to delete** — removing a block from the file does not delete the reservation; `import` skips absent/unchanged entries. Use `gofi ips rm`.
- **Applying a mutating command without user review** — `ips import`/`add`/`rm`/`clear`, `dns rm`, `users rm`, and `profile import` change live config. Never run one until the user has reviewed the input and `--dry-run` output and approved (see the review gate).
- **Looking in `clients` for an offline device** — `clients` is live stations only. Use `gofi users` for devices not currently connected.
- **Missing credentials** — with no local creds (`UNIFI_USERNAME`/`UNIFI_PASSWORD`) or connector creds (`UNIFI_API_KEY`/`UNIFI_CONSOLE_ID`), auth fails; ask the user rather than guessing.
- **Passing `--secure` against a self-signed cert** — `--secure` enforces TLS verification (local mode only) and will fail on a stock UDM's self-signed cert; omit it unless the controller has a verifiable cert.
- **Committing a `--with-keys` profile export** — it contains WiFi passphrases in cleartext. Treat it as a secret.
