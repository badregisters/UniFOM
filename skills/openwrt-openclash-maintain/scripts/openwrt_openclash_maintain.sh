#!/usr/bin/env bash
set -euo pipefail

# Automated maintenance for OpenWrt + OpenClash:
#   1. Verify board identity & OpenClash runtime
#   2. Check / update OpenClash kernel (auto-detect Oix / Smart / Meta)
#   3. Update config subscriptions + force-refresh all proxy providers
#   4. Force speed test all providers & auto-select proxy groups

OPENWRT_HOST="${OPENWRT_HOST:-}"
OPENWRT_USER="${OPENWRT_USER:-root}"
OPENWRT_PORT="${OPENWRT_PORT:-22}"
SSH_KEY="${SSH_KEY:-}"
OPENWRT_PASSWORD="${OPENWRT_PASSWORD:-}"
EMPTY_PASSWORD="${EMPTY_PASSWORD:-0}"
EXPECTED_BOARD="${EXPECTED_BOARD:-}"
CORE_TYPE="${CORE_TYPE:-auto}"
TEST_URL="${TEST_URL:-https://cp.cloudflare.com/generate_204}"
DELAY_TIMEOUT_MS="${DELAY_TIMEOUT_MS:-5000}"
PROVIDER_RETRIES="${PROVIDER_RETRIES:-1}"
SKIP_CORE="${SKIP_CORE:-0}"
SKIP_SUBS="${SKIP_SUBS:-0}"
SKIP_SPEEDTEST="${SKIP_SPEEDTEST:-0}"
STRICT_HOST_KEY="${STRICT_HOST_KEY:-accept-new}"
DRY_RUN="${DRY_RUN:-0}"

usage() {
  cat <<'EOF'
Usage: openwrt_openclash_maintain.sh --host <IP_OR_HOST> [options]

Connection & Auth:
  --host <host>              OpenWrt IP or hostname (or env OPENWRT_HOST) [required]
  --user <user>              SSH user (default: root, or env OPENWRT_USER)
  --port <port>              SSH port (default: 22, or env OPENWRT_PORT)
  --key <path>               SSH private key path (or env SSH_KEY)
  --empty-password           Authenticate with empty password via SSH_ASKPASS (or env EMPTY_PASSWORD=1)
  --expect-board <substr>    Require board/model substring match (e.g. QEMU, R2S, R4S)

  Note: For password auth, pass OPENWRT_PASSWORD in environment (uses native OpenSSH SSH_ASKPASS).

Behavior:
  --core-type <type>         auto | Oix | Smart | Meta (default: auto)
  --test-url <url>           Delay test URL (default: https://cp.cloudflare.com/generate_204)
  --timeout-ms <ms>          Group delay test timeout in ms (default: 5000)
  --provider-retries <n>     Retries for failed proxy-provider updates (default: 1)
  --skip-core                Skip kernel update check
  --skip-subs                Skip config & proxy-provider updates
  --skip-speedtest           Skip forced speed tests
  --dry-run                  Validate inputs and print planned execution without connecting
  -h, --help                 Show this help
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --host) OPENWRT_HOST="$2"; shift 2 ;;
    --user) OPENWRT_USER="$2"; shift 2 ;;
    --port) OPENWRT_PORT="$2"; shift 2 ;;
    --key) SSH_KEY="$2"; shift 2 ;;
    --empty-password) EMPTY_PASSWORD=1; shift ;;
    --expect-board) EXPECTED_BOARD="$2"; shift 2 ;;
    --core-type) CORE_TYPE="$2"; shift 2 ;;
    --test-url) TEST_URL="$2"; shift 2 ;;
    --timeout-ms) DELAY_TIMEOUT_MS="$2"; shift 2 ;;
    --provider-retries) PROVIDER_RETRIES="$2"; shift 2 ;;
    --skip-core) SKIP_CORE=1; shift ;;
    --skip-subs) SKIP_SUBS=1; shift ;;
    --skip-speedtest) SKIP_SPEEDTEST=1; shift ;;
    --dry-run) DRY_RUN=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
done

if [ -z "$OPENWRT_HOST" ]; then
  echo "ERROR: --host or OPENWRT_HOST is required." >&2
  usage >&2
  exit 2
fi

case "$DELAY_TIMEOUT_MS" in
  ''|*[!0-9]*) echo "ERROR: --timeout-ms must be an integer." >&2; exit 2 ;;
esac
case "$PROVIDER_RETRIES" in
  ''|*[!0-9]*) echo "ERROR: --provider-retries must be an integer." >&2; exit 2 ;;
esac
case "$OPENWRT_PORT" in
  ''|*[!0-9]*) echo "ERROR: --port must be an integer." >&2; exit 2 ;;
esac

if [ -n "$SSH_KEY" ]; then
  SSH_KEY="${SSH_KEY/#\~/$HOME}"
  if [ ! -f "$SSH_KEY" ]; then
    echo "ERROR: SSH key not found: $SSH_KEY" >&2
    exit 2
  fi
fi

auth_mode="agent-or-default"
if [ -n "$SSH_KEY" ]; then
  auth_mode="key ($SSH_KEY)"
elif [ -n "$OPENWRT_PASSWORD" ]; then
  auth_mode="password (env OPENWRT_PASSWORD)"
elif [ "$EMPTY_PASSWORD" = "1" ]; then
  auth_mode="empty-password"
fi

if [ "$DRY_RUN" = "1" ]; then
  cat <<EOF
=== DRY RUN ===
Target:           ${OPENWRT_USER}@${OPENWRT_HOST}:${OPENWRT_PORT}
Auth mode:        ${auth_mode}
Expected board:   ${EXPECTED_BOARD:-<any>}
Core type:        ${CORE_TYPE}
Test URL:         ${TEST_URL}
Delay timeout:    ${DELAY_TIMEOUT_MS}ms
Provider retries: ${PROVIDER_RETRIES}
Stages:           core=$((1 - SKIP_CORE)) subs=$((1 - SKIP_SUBS)) speedtest=$((1 - SKIP_SPEEDTEST))
EOF
  exit 0
fi

# Build remote script to execute on OpenWrt via stdin (avoids nested quoting issues
# and never leaks secrets into process arguments).
REMOTE_SCRIPT="$(cat <<'REMOTE_EOF'
set -u

EXPECTED_BOARD="$1"
REQ_CORE_TYPE="$2"
TEST_URL="$3"
DELAY_TIMEOUT_MS="$4"
PROVIDER_RETRIES="$5"
SKIP_CORE="$6"
SKIP_SUBS="$7"
SKIP_SPEEDTEST="$8"

CORE_CHANGED="no"
CONFIG_CHANGED="no"

redact_urls() {
  sed -E 's#https?://[^/[:space:]】"]+(/[^[:space:]】"]*)?#<REDACTED_URL>#g'
}

wait_controller() {
  local port="$1"
  local secret="$2"
  local i=0
  while [ "$i" -lt 30 ]; do
    if curl -sS -m 3 -H "Authorization: Bearer $secret" "http://127.0.0.1:$port/version" >/dev/null 2>&1; then
      return 0
    fi
    i=$((i + 1))
    sleep 2
  done
  return 1
}

echo "=== [0/4] DEVICE IDENTITY & RUNTIME ==="
BOARD_JSON="$(ubus call system board 2>/dev/null || true)"
printf '%s\n' "$BOARD_JSON"

if [ -n "$EXPECTED_BOARD" ]; then
  if ! printf '%s' "$BOARD_JSON" | grep -qi "$EXPECTED_BOARD"; then
    echo "ERROR: Board mismatch! Expected substring '$EXPECTED_BOARD' not found." >&2
    exit 10
  fi
  echo "Board check passed (matched '$EXPECTED_BOARD')."
fi

PORT="$(uci -q get openclash.config.cn_port || echo 9090)"
SECRET="$(uci -q get openclash.config.dashboard_password || true)"
UCI_CORE_TYPE="$(uci -q get openclash.config.core_type || true)"
SMART_ENABLE="$(uci -q get openclash.config.smart_enable || echo 0)"
HAS_OIX_TOKEN="no"
if [ -n "$(uci -q get openclash.config.oix_token || true)" ]; then
  HAS_OIX_TOKEN="yes"
fi

if [ "$REQ_CORE_TYPE" = "auto" ]; then
  if [ "$HAS_OIX_TOKEN" = "yes" ] || [ "$UCI_CORE_TYPE" = "Oix" ]; then
    RESOLVED_CORE="Oix"
  elif [ "$SMART_ENABLE" = "1" ] || [ "$UCI_CORE_TYPE" = "Smart" ]; then
    RESOLVED_CORE="Smart"
  elif [ -n "$UCI_CORE_TYPE" ]; then
    RESOLVED_CORE="$UCI_CORE_TYPE"
  else
    RESOLVED_CORE="Meta"
  fi
else
  RESOLVED_CORE="$REQ_CORE_TYPE"
fi

ACTIVE_CONFIG="$(uci -q get openclash.config.config_path || echo '<unknown>')"
echo "Active config: $ACTIVE_CONFIG"
echo "Controller port: $PORT | UCI core_type: ${UCI_CORE_TYPE:-<unset>} | Resolved core: $RESOLVED_CORE"

if ! pgrep -f "/etc/openclash/clash" >/dev/null 2>&1; then
  echo "WARNING: /etc/openclash/clash process is not currently running."
fi

# ---------------------------------------------------------------------------
# Stage 1: Kernel update
# ---------------------------------------------------------------------------
if [ "$SKIP_CORE" = "0" ]; then
  echo ""
  echo "=== [1/4] KERNEL UPDATE ($RESOLVED_CORE) ==="
  CORE_BIN="/etc/openclash/core/clash_meta"
  [ -x "$CORE_BIN" ] || CORE_BIN="/etc/openclash/clash"

  BEFORE_CORE="$("$CORE_BIN" -v 2>/dev/null | head -n 2 || echo '<unavailable>')"
  BEFORE_HASH="$(sha256sum "$CORE_BIN" 2>/dev/null | awk '{print $1}' || true)"
  BEFORE_LINES="$(wc -l < /tmp/openclash.log 2>/dev/null || echo 0)"
  echo "Before: $(printf '%s' "$BEFORE_CORE" | head -n 1)"

  /usr/share/openclash/openclash_core.sh "$RESOLVED_CORE" || true

  AFTER_CORE="$("$CORE_BIN" -v 2>/dev/null | head -n 2 || echo '<unavailable>')"
  AFTER_HASH="$(sha256sum "$CORE_BIN" 2>/dev/null | awk '{print $1}' || true)"
  echo "After:  $(printf '%s' "$AFTER_CORE" | head -n 1)"

  if [ -n "$BEFORE_HASH" ] && [ -n "$AFTER_HASH" ] && [ "$BEFORE_HASH" != "$AFTER_HASH" ]; then
    CORE_CHANGED="yes"
    echo "Kernel binary changed; waiting for Mihomo controller on 127.0.0.1:$PORT..."
    wait_controller "$PORT" "$SECRET" || echo "WARNING: Controller not ready after 60s."
  else
    echo "Kernel unchanged (already up to date or no update applied)."
  fi

  if [ -f /tmp/openclash_version_history.json ]; then
    echo "Version cache: $(cat /tmp/openclash_version_history.json)"
  fi
  echo "Kernel log delta:"
  tail -n +$((BEFORE_LINES + 1)) /tmp/openclash.log 2>/dev/null \
    | grep -E "\[Tip\]|\[Info\]|\[Warning\]|\[Error\]|Core" \
    | redact_urls | tail -n 20 || true
else
  echo ""
  echo "=== [1/4] KERNEL UPDATE (SKIPPED) ==="
fi

# ---------------------------------------------------------------------------
# Stage 2: Subscriptions (config + proxy providers)
# ---------------------------------------------------------------------------
if [ "$SKIP_SUBS" = "0" ]; then
  echo ""
  echo "=== [2/4] CONFIG SUBSCRIPTION UPDATE ==="
  BEFORE_LINES="$(wc -l < /tmp/openclash.log 2>/dev/null || echo 0)"
  BEFORE_CFGS="$(sha256sum /etc/openclash/config/*.yaml 2>/dev/null || true)"
  echo "Before config hashes:"
  printf '%s\n' "$BEFORE_CFGS"

  /usr/share/openclash/openclash.sh >/dev/null 2>&1 || true

  AFTER_CFGS="$(sha256sum /etc/openclash/config/*.yaml 2>/dev/null || true)"
  echo "After config hashes:"
  printf '%s\n' "$AFTER_CFGS"

  if [ "$BEFORE_CFGS" != "$AFTER_CFGS" ]; then
    CONFIG_CHANGED="yes"
    echo "Config files changed; waiting for Mihomo controller on 127.0.0.1:$PORT..."
    wait_controller "$PORT" "$SECRET" || echo "WARNING: Controller not ready after 60s."
  fi

  echo "Subscription log delta (URLs redacted):"
  tail -n +$((BEFORE_LINES + 1)) /tmp/openclash.log 2>/dev/null \
    | grep -E "\[Tip\]|\[Info\]|\[Warning\]|\[Error\]|Config|Update|Restart|Successful|Failed|No Change" \
    | redact_urls | tail -n 40 || true

  echo ""
  echo "=== [2.5/4] PROXY PROVIDER REFRESH ==="
  wait_controller "$PORT" "$SECRET" || { echo "ERROR: Controller unreachable on 127.0.0.1:$PORT" >&2; exit 20; }

  SECRET="$SECRET" PORT="$PORT" PROVIDER_RETRIES="$PROVIDER_RETRIES" lua -e '
local json = require "luci.jsonc"
local retries = tonumber(os.getenv("PROVIDER_RETRIES")) or 1
local function urlencode(s)
  return s:gsub("([^%w%-_%.~])", function(c) return string.format("%%%02X", string.byte(c)) end)
end
local function curl_req(method, path, timeout)
  local cmd = string.format(
    "curl -sS -m %d -w \"\n%%{http_code}\" -X %s -H \"Authorization: Bearer %s\" \"http://127.0.0.1:%s%s\"",
    timeout or 60, method, os.getenv("SECRET"), os.getenv("PORT"), path
  )
  local f = io.popen(cmd)
  local out = f:read("*a")
  f:close()
  local body, code = out:match("^(.*)\n(%d+)$")
  return tonumber(code), body or ""
end

local code, body = curl_req("GET", "/providers/proxies", 30)
assert(code == 200, "GET /providers/proxies failed: HTTP " .. tostring(code))
local data = json.parse(body)
local names = {}
for k, v in pairs(data.providers or {}) do
  if v.vehicleType ~= "Compatible" then
    table.insert(names, k)
  end
end
table.sort(names)

print("Before:")
for _, name in ipairs(names) do
  local p = data.providers[name]
  print(string.format("  %s | vehicle=%s | nodes=%d | updatedAt=%s", name, tostring(p.vehicleType), #(p.proxies or {}), tostring(p.updatedAt)))
end

print("Updating:")
for _, name in ipairs(names) do
  local enc = urlencode(name)
  local attempt = 0
  local ucode, ubody = 0, ""
  while attempt <= retries do
    attempt = attempt + 1
    ucode, ubody = curl_req("PUT", "/providers/proxies/" .. enc, 60)
    if ucode == 204 or ucode == 200 then
      break
    end
    if attempt <= retries then
      print(string.format("  PUT %s attempt %d -> HTTP %s (%s), retrying...", name, attempt, tostring(ucode), ubody:gsub("%s+", " "):sub(1, 120)))
    end
  end
  print(string.format("  PUT %s -> HTTP %s (attempts=%d) %s", name, tostring(ucode), attempt, ubody:gsub("%s+", " "):sub(1, 120)))
end

local code2, body2 = curl_req("GET", "/providers/proxies", 30)
if code2 == 200 then
  local data2 = json.parse(body2)
  print("After:")
  for _, name in ipairs(names) do
    local p = data2.providers[name]
    if p then
      print(string.format("  %s | vehicle=%s | nodes=%d | updatedAt=%s", name, tostring(p.vehicleType), #(p.proxies or {}), tostring(p.updatedAt)))
    end
  end
end
'
else
  echo ""
  echo "=== [2/4] SUBSCRIPTION UPDATE (SKIPPED) ==="
fi

# ---------------------------------------------------------------------------
# Stage 3: Forced speed test for all nodes & groups
# ---------------------------------------------------------------------------
if [ "$SKIP_SPEEDTEST" = "0" ]; then
  echo ""
  echo "=== [3/4] FORCED SPEED TEST (ALL PROVIDERS & AUTO GROUPS) ==="
  wait_controller "$PORT" "$SECRET" || { echo "ERROR: Controller unreachable on 127.0.0.1:$PORT" >&2; exit 21; }

  SECRET="$SECRET" PORT="$PORT" TEST_URL="$TEST_URL" DELAY_TIMEOUT_MS="$DELAY_TIMEOUT_MS" lua -e '
local json = require "luci.jsonc"
local function urlencode(s)
  return s:gsub("([^%w%-_%.~])", function(c) return string.format("%%%02X", string.byte(c)) end)
end
local function curl_req(method, path, timeout)
  local cmd = string.format(
    "curl -sS -m %d -w \"\n%%{http_code}\" -X %s -H \"Authorization: Bearer %s\" \"http://127.0.0.1:%s%s\"",
    timeout or 60, method, os.getenv("SECRET"), os.getenv("PORT"), path
  )
  local f = io.popen(cmd)
  local out = f:read("*a")
  f:close()
  local body, code = out:match("^(.*)\n(%d+)$")
  return tonumber(code), body or ""
end

local _, pbody = curl_req("GET", "/providers/proxies", 30)
local pdata = json.parse(pbody)
local providers = {}
for k, v in pairs(pdata.providers or {}) do
  if v.vehicleType ~= "Compatible" then
    table.insert(providers, k)
  end
end
table.sort(providers)

print("Provider healthchecks:")
for _, name in ipairs(providers) do
  local t0 = os.time()
  local code, body = curl_req("GET", "/providers/proxies/" .. urlencode(name) .. "/healthcheck", 120)
  print(string.format("  healthcheck %s -> HTTP %s (%ds) %s", name, tostring(code), os.time() - t0, body:gsub("%s+", " "):sub(1, 100)))
end

local _, gbody = curl_req("GET", "/proxies", 30)
local gdata = json.parse(gbody)
local auto_groups = {}
for k, v in pairs(gdata.proxies or {}) do
  if v.type == "URLTest" or v.type == "Fallback" or v.type == "LoadBalance" then
    table.insert(auto_groups, k)
  end
end
table.sort(auto_groups)

local enc_url = urlencode(os.getenv("TEST_URL"))
local timeout_ms = os.getenv("DELAY_TIMEOUT_MS")
print("Auto-select group delay tests:")
for _, g in ipairs(auto_groups) do
  local code, body = curl_req("GET", "/group/" .. urlencode(g) .. "/delay?timeout=" .. timeout_ms .. "&url=" .. enc_url, 60)
  local ok_cnt = 0
  if code == 200 and body then
    local d = json.parse(body)
    if type(d) == "table" then
      for _, ms in pairs(d) do
        if type(ms) == "number" and ms > 0 then ok_cnt = ok_cnt + 1 end
      end
    end
  end
  print(string.format("  group %s -> HTTP %s | responsive=%d", g, tostring(code), ok_cnt))
end

local _, pbody2 = curl_req("GET", "/providers/proxies", 30)
local pdata2 = json.parse(pbody2)
print("Per-provider speed test summary:")
local total_nodes, total_alive = 0, 0
for _, name in ipairs(providers) do
  local p = pdata2.providers[name]
  local proxies = (p and p.proxies) or {}
  local alive, dead = 0, 0
  local best_name, best_ms = "none", 999999
  local delays = {}
  for _, n in ipairs(proxies) do
    local ms = 0
    if n.history and #n.history > 0 then
      ms = tonumber(n.history[#n.history].delay) or 0
    end
    if ms > 0 then
      alive = alive + 1
      table.insert(delays, ms)
      if ms < best_ms then best_ms = ms; best_name = n.name end
    else
      dead = dead + 1
    end
  end
  table.sort(delays)
  local median = (#delays > 0) and delays[math.ceil(#delays / 2)] or 0
  total_nodes = total_nodes + #proxies
  total_alive = total_alive + alive
  print(string.format("  %s: total=%d, alive=%d, timeout/0=%d, fastest=%dms (%s), median=%dms",
    name, #proxies, alive, dead, best_ms == 999999 and 0 or best_ms, best_name, median))
end
print(string.format("ALL PROVIDERS: total=%d, alive=%d, timeout/0=%d", total_nodes, total_alive, total_nodes - total_alive))

local _, gbody2 = curl_req("GET", "/proxies", 30)
local gdata2 = json.parse(gbody2)
local all_groups = {}
for k, v in pairs(gdata2.proxies or {}) do
  if v.type == "Selector" or v.type == "URLTest" or v.type == "Fallback" or v.type == "LoadBalance" then
    table.insert(all_groups, k)
  end
end
table.sort(all_groups)
print("Current group selections:")
for _, g in ipairs(all_groups) do
  local v = gdata2.proxies[g]
  print(string.format("  [%s] %s -> %s", tostring(v.type), g, tostring(v.now)))
end
'
else
  echo ""
  echo "=== [3/4] FORCED SPEED TEST (SKIPPED) ==="
fi

echo ""
echo "=== [4/4] SUMMARY FLAGS ==="
DNS_CHECK="no"
if [ "$CORE_CHANGED" = "yes" ] || [ "$CONFIG_CHANGED" = "yes" ]; then
  DNS_CHECK="yes"
fi
echo "CORE_CHANGED=$CORE_CHANGED"
echo "CONFIG_CHANGED=$CONFIG_CHANGED"
echo "DNS_LEAK_CHECK_REQUIRED=$DNS_CHECK"
REMOTE_EOF
)"

# Safely single-quote arguments for remote sh -s -- ...
sh_quote() {
  printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"
}

REMOTE_CMD="sh -s -- $(sh_quote "$EXPECTED_BOARD") $(sh_quote "$CORE_TYPE") $(sh_quote "$TEST_URL") $(sh_quote "$DELAY_TIMEOUT_MS") $(sh_quote "$PROVIDER_RETRIES") $(sh_quote "$SKIP_CORE") $(sh_quote "$SKIP_SUBS") $(sh_quote "$SKIP_SPEEDTEST")"

SSH_OPTS=(-p "$OPENWRT_PORT" -o ConnectTimeout=8 -o StrictHostKeyChecking="$STRICT_HOST_KEY")

run_ssh_with_askpass() {
  local askpass_file rc
  askpass_file="$(mktemp)"
  chmod 700 "$askpass_file"
  trap 'rm -f "$askpass_file"' INT TERM EXIT
  cat > "$askpass_file" <<'ASK_EOF'
#!/bin/sh
printf '%s\n' "${OPENWRT_PASSWORD:-}"
ASK_EOF
  rc=0
  printf '%s\n' "$REMOTE_SCRIPT" | \
    SSH_ASKPASS="$askpass_file" SSH_ASKPASS_REQUIRE=force DISPLAY=none \
    ssh "${SSH_OPTS[@]}" -o PreferredAuthentications=password,keyboard-interactive "${OPENWRT_USER}@${OPENWRT_HOST}" "$REMOTE_CMD" || rc=$?
  rm -f "$askpass_file"
  trap - INT TERM EXIT
  return "$rc"
}

if [ -n "$SSH_KEY" ]; then
  SSH_OPTS+=(-i "$SSH_KEY" -o BatchMode=yes)
  printf '%s\n' "$REMOTE_SCRIPT" | ssh "${SSH_OPTS[@]}" "${OPENWRT_USER}@${OPENWRT_HOST}" "$REMOTE_CMD"
elif [ -n "$OPENWRT_PASSWORD" ]; then
  run_ssh_with_askpass
elif [ "$EMPTY_PASSWORD" = "1" ]; then
  OPENWRT_PASSWORD="" run_ssh_with_askpass
else
  SSH_OPTS+=(-o BatchMode=yes)
  printf '%s\n' "$REMOTE_SCRIPT" | ssh "${SSH_OPTS[@]}" "${OPENWRT_USER}@${OPENWRT_HOST}" "$REMOTE_CMD"
fi
