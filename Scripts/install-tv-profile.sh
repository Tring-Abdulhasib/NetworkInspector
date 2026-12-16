#!/bin/zsh
# Sends Pigeon's profile, signed, to Apple TVs paired with this Mac's Xcode, with no typing on the TV.
# tvOS still asks for one confirmation: open Settings on the TV and select the Pigeon profile.
#
#   Scripts/install-tv-profile.sh                 # every awake paired Apple TV
#   Scripts/install-tv-profile.sh "Living Room"   # only the TVs named (as in Xcode's device list)
#   Scripts/install-tv-profile.sh --list          # show paired Apple TVs and whether they're awake
#
# Pigeon must be running: the profile comes from it, with the Wi-Fi and proxy set in Setup.
# Pair a TV once: Settings › Remotes and Devices › Remote App and Devices on the TV, then
# Xcode › Window › Devices and Simulators on the Mac.
set -euo pipefail

PORT="${NETWORK_INSPECTOR_PORT:-9090}"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

xcrun devicectl list devices --quiet --json-output "$WORK/devices.json" >/dev/null
# One line per paired physical Apple TV: identifier<TAB>name<TAB>awake|asleep<TAB>tvOS version
/usr/bin/python3 -I - "$WORK/devices.json" > "$WORK/tvs.tsv" <<'PY'
import json, sys
for d in json.load(open(sys.argv[1]))["result"]["devices"]:
    hw, props, conn = d.get("hardwareProperties", {}), d.get("deviceProperties", {}), d.get("connectionProperties", {})
    if hw.get("platform") == "tvOS" and hw.get("reality") == "physical" and conn.get("pairingState") == "paired":
        awake = "asleep" if conn.get("tunnelState", "unavailable") == "unavailable" else "awake"
        print("\t".join([d["identifier"], props.get("name", "Apple TV"), awake, props.get("osVersionNumber", "?")]))
PY

if [[ "${1:-}" == "--list" ]]; then
    awk -F'\t' '{ printf "%-24s tvOS %-8s %s\n", $2, $4, $3 }' "$WORK/tvs.tsv"
    exit 0
fi

if ! curl -sf --noproxy '*' -m 5 -o "$WORK/unsigned.mobileconfig" "http://127.0.0.1:$PORT/profile"; then
    echo "Pigeon isn't running on port $PORT. Open it first." >&2
    exit 1
fi

# devicectl only takes a signed profile: sign it with Pigeon's root certificate.
CA="$HOME/Library/Application Support/NetworkInspector"
if ! /usr/bin/openssl smime -sign -binary -nodetach -outform der -in "$WORK/unsigned.mobileconfig" \
        -out "$WORK/Pigeon.mobileconfig" -signer "$CA/ca-cert.pem" -inkey "$CA/ca-key.pem" 2>"$WORK/sign.log"; then
    echo "Couldn't sign the profile:" >&2
    sed 's/^/  /' "$WORK/sign.log" >&2
    exit 1
fi

failures=0
targets=0
while IFS=$'\t' read -r id name state os; do
    if (( $# > 0 )); then
        wanted=0
        for want in "$@"; do [[ "$name" == "$want" ]] && wanted=1; done
        (( wanted )) || continue
    elif [[ "$state" != "awake" ]]; then
        echo "Skipping $name: asleep or unreachable"
        continue
    fi
    targets=$((targets + 1))
    echo -n "Sending to $name (tvOS $os)… "
    if out=$(xcrun devicectl device profile install --device "$id" --type configuration --timeout 60 "$WORK/Pigeon.mobileconfig" 2>&1); then
        echo "sent. On the TV, open Settings and select the Pigeon profile to install it."
    else
        failures=$((failures + 1))
        echo "failed"
        if [[ "$out" == *4016* || "$out" == *"usage assertion"* ]]; then
            echo "  The TV is asleep or can't be reached. Wake it with the remote and try again."
        else
            echo "$out" | grep -v -- '----' | grep -m2 -iE "error|failed|invalid" | sed 's/^ *ERROR: //; s/^ */  /'
        fi
    fi
done < "$WORK/tvs.tsv"

if (( targets == 0 )); then
    echo "No matching awake Apple TV. Run with --list to see the paired ones." >&2
    exit 1
fi
exit $(( failures > 0 ))
