#!/bin/bash
# Local and CI simulator run. Override DESTINATION_ID to select another iPhone.
set -euo pipefail
cd "$(dirname "$0")/.."
xcodebuild -version
xcodegen generate
if [[ -z "${DESTINATION_ID:-}" ]]; then
    DESTINATION_ID=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
devices = json.load(sys.stdin)["devices"]
phones = [(key, d) for key, group in devices.items()
          if ".iOS-" in key and int(key.split(".iOS-")[1].split("-")[0]) >= 26
          for d in group if d["name"].startswith("iPhone")]
if not phones: sys.exit("Install an iOS 26 or newer iPhone Simulator runtime")
phones.sort(key=lambda x: (x[1]["name"] == "iPhone 17 Pro", x[0], x[1]["name"]), reverse=True)
print(phones[0][1]["udid"])')
fi
results="${RESULTS_DIR:-.build/ios-$(date +%Y%m%d-%H%M%S)}"
mkdir -p "$results"
export_screens() {
    if [[ -d "$results/tests.xcresult" ]]; then
        xcrun xcresulttool export attachments --path "$results/tests.xcresult" --output-path "$results/screens"
    fi
}
trap export_screens EXIT
xcodebuild test -project Languify.xcodeproj -scheme Languify -configuration Debug \
    -destination "platform=iOS Simulator,id=$DESTINATION_ID" -parallel-testing-enabled NO -test-timeouts-enabled YES -default-test-execution-time-allowance 360 \
    -derivedDataPath .build/DerivedData -resultBundlePath "$results/tests.xcresult" \
    LANGUIFY_API_BASE_URL= LANGUIFY_ENABLE_ACCOUNT=NO LANGUIFY_ENABLE_STORE=NO
