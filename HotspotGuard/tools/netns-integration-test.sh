#!/usr/bin/env bash
# Runs NetnsIntegrationTest: the real FirewallManager / HotspotScanner / hgsniff against a
# simulated phone (network namespaces) with Android-like tethering rules and a fake SocialGate.
# Linux host, root, iproute2, iptables, gcc required.   Usage: tools/netns-integration-test.sh [nft|legacy]
set -euo pipefail
cd "$(dirname "$0")/.."
BACKEND="${1:-nft}"
FAKE="$(mktemp -d)"
trap 'rm -rf "$FAKE"' EXIT

# Fake `su`: every root command of the app runs inside the simulated phone namespace.
cat > "$FAKE/su" <<'SU'
#!/bin/sh
if [ "${1:-}" = "-c" ]; then shift; exec ip netns exec hg-phone sh -c "$*"; fi
exec ip netns exec hg-phone sh
SU
chmod +x "$FAKE/su"

if [ "$BACKEND" = "legacy" ]; then   # Android uses iptables-legacy
  ln -s "$(command -v iptables-legacy)" "$FAKE/iptables"
  ln -s "$(command -v iptables-legacy-restore)" "$FAKE/iptables-restore"
fi
gcc -O2 -Wall -Wextra -Werror -o "$FAKE/hgsniff" app/src/main/native/hgsniff.c

echo "== backend: $BACKEND ($(PATH="$FAKE:$PATH" iptables --version)) =="
HG_NETNS_IT=1 HG_SNIFF_BIN="$FAKE/hgsniff" PATH="$FAKE:$PATH" \
  ./gradlew :app:testDebugUnitTest --tests 'com.hotspotguard.NetnsIntegrationTest' --rerun-tasks --no-daemon \
  | grep -vE '^Picked up' | grep -E 'NetnsIntegrationTest|Error|expected|at com\.hotspotguard|HOTSPOT_GUARD|pkts|DROP|RETURN|BUILD|tests completed|backend' \
  ; exit "${PIPESTATUS[0]}"
