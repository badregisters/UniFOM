---
name: openwrt-openclash-maintain
description: >-
  Connect to an OpenWrt router running OpenClash (e.g., UTM VM, NanoPi R2S/R4S)
  over SSH and automatically run kernel update, config and proxy-provider
  subscription updates, and forced speed tests across all nodes and auto-select
  groups. Use when the user asks to maintain, update core, refresh
  subscriptions, or force speed-test nodes on OpenWrt / OpenClash.
---

# OpenWrt OpenClash Maintain

Automate the full OpenWrt OpenClash maintenance pipeline via [openwrt_openclash_maintain.sh](./scripts/openwrt_openclash_maintain.sh):
1. Verify SSH target identity and OpenClash runtime.
2. Check/update the active OpenClash kernel (`Oix` / `Smart` / `Meta`, auto-detected from UCI).
3. Update OpenClash config subscriptions (`openclash.sh`) and force-refresh all Mihomo proxy providers (with automatic retry on transient failures).
4. Force healthcheck speed tests on all providers and delay refreshes on all `URLTest` / `Fallback` / `LoadBalance` proxy groups, then report latency and selector summaries.

## Input Variables

Collect only the missing target parameters from the user before running; do not guess an IP if unspecified, and verify board identity when multiple devices share an IP (e.g. `10.0.1.254` shared by UTM and R2S/R4S).

| Variable / Flag | Required | Default | Description |
| --- | --- | --- | --- |
| `OPENWRT_HOST` / `--host` | Yes | — | OpenWrt IP or hostname (e.g. `10.0.1.254`). |
| `OPENWRT_USER` / `--user` | No | `root` | SSH username. |
| `OPENWRT_PORT` / `--port` | No | `22` | SSH port. |
| `SSH_KEY` / `--key` | Auth* | — | Path to SSH private key (e.g. `~/.ssh/utm_openwrt_ed25519`). |
| `OPENWRT_PASSWORD` (env) | Auth* | — | SSH password passed via environment variable only (uses native OpenSSH `SSH_ASKPASS`, never written to disk or CLI args). |
| `EMPTY_PASSWORD=1` / `--empty-password` | Auth* | `0` | Use empty SSH password via native `SSH_ASKPASS` (for trusted LAN management images). |
| `EXPECTED_BOARD` / `--expect-board` | No | — | Substring required in `ubus call system board` (e.g. `QEMU`, `R2S`, `R4S`). Aborts if mismatched. |
| `CORE_TYPE` / `--core-type` | No | `auto` | Kernel type (`auto`, `Oix`, `Smart`, `Meta`). `auto` detects from router UCI. |
| `TEST_URL` / `--test-url` | No | `https://cp.cloudflare.com/generate_204` | URL used for group delay tests. |
| `DELAY_TIMEOUT_MS` / `--timeout-ms` | No | `5000` | Per-node delay test timeout in milliseconds. |
| `PROVIDER_RETRIES` / `--provider-retries` | No | `1` | Retry count for failed proxy-provider updates. |
| `--skip-core` / `--skip-subs` / `--skip-speedtest` | No | off | Optionally skip individual stages. |

\*Auth: Provide one of `--key`, `OPENWRT_PASSWORD` env var, `--empty-password`, or rely on an already-loaded SSH agent / `~/.ssh/config`.

## Execution

Run the helper script with the user-supplied variables:

```sh
./skills/openwrt-openclash-maintain/scripts/openwrt_openclash_maintain.sh \
  --host "$OPENWRT_HOST" \
  --user "${OPENWRT_USER:-root}" \
  --key "$SSH_KEY" \
  --expect-board "${EXPECTED_BOARD:-}"
```

Or with environment variables:

```sh
OPENWRT_HOST=10.0.1.254 SSH_KEY=~/.ssh/utm_openwrt_ed25519 EXPECTED_BOARD=QEMU \
  ./skills/openwrt-openclash-maintain/scripts/openwrt_openclash_maintain.sh
```

## Safety and Verification Rules

- **Never print secrets**: Never echo `dashboard_password`, `oix_token`, `oix_passwd`, `OPENWRT_PASSWORD`, subscription URLs, or proxy node server addresses. The script automatically redacts URLs from OpenClash logs.
- **Do not reverse-engineer Oix core**: Only invoke OpenClash's built-in `/usr/share/openclash/openclash_core.sh`; never replace an `Oix` core with upstream `Meta` unless explicitly requested.
- **Preserve provider caches**: If a provider update fails after retry (e.g. upstream `503` timeout), keep the cached provider file intact and report the failure alongside remaining healthy providers.
- **Post-run DNS leak check**: Inspect `DNS_LEAK_CHECK_REQUIRED` at the end of script output:
  - If `yes` (kernel upgraded or YAML config changed), perform the `https://ipleak.net` DNS leak verification on a target device routed through this OpenWrt per [docs/build-validation.md](../../docs/build-validation.md) before reporting full validation.
  - If `no` (kernel already latest and config unchanged), state explicitly in the final summary that no config/kernel change occurred and `ipleak.net` was not re-tested.

For detailed operational notes and baseline results, see [docs/HANDOFF_UTM_OPENCLASH_MAINTENANCE.md](../../docs/HANDOFF_UTM_OPENCLASH_MAINTENANCE.md).
