#!/bin/bash
# Builds and tests LumenUI. Used by .github/workflows/ci.yml; also runs locally:
#
#   scripts/ci.sh test-macos     unit, shader and render tests on macOS
#   scripts/ci.sh test-ios       the same on the newest available iPhone simulator
#   scripts/ci.sh perf           performance tests on macOS, Release build
#   scripts/ci.sh demo           builds both demo apps
#   scripts/ci.sh all            everything above
#
# Result bundles go to build/results/ (open them in Xcode).
# SKIP_SNAPSHOTS=1 leaves out the comparisons with the reference images, which
# belong to one GPU and one system version.

set -euo pipefail
cd "$(dirname "$0")/.."

RESULTS="build/results"
DERIVED="build/DerivedData"
mkdir -p "$RESULTS"

# The package scheme that includes the test target.
package_scheme() {
    xcodebuild -list -json 2>/dev/null | python3 -c '
import json, sys
schemes = json.load(sys.stdin).get("workspace", {}).get("schemes", [])
print("LumenUI-Package" if "LumenUI-Package" in schemes else "LumenUI")
'
}

# Newest iOS runtime, first iPhone in it.
ios_simulator() {
    xcrun simctl list devices available --json | python3 -c '
import json, sys
best = None
for runtime, devices in json.load(sys.stdin)["devices"].items():
    if ".iOS-" not in runtime:
        continue
    version = tuple(int(p) for p in runtime.rsplit(".", 1)[-1].split("-")[1:] if p.isdigit())
    for device in devices:
        if device["name"].startswith("iPhone") and (best is None or version > best[0]):
            best = (version, device["udid"], device["name"])
if best is None:
    sys.exit("No available iPhone simulator")
print(best[1])
'
}

run_tests() {
    local name="$1" destination="$2"
    shift 2
    local bundle="$RESULTS/$name.xcresult"
    rm -rf "$bundle"
    if [ "${SKIP_SNAPSHOTS:-0}" = 1 ]; then
        set -- "$@" -skip-testing:LumenUITests/RenderTests/testSnapshots
    fi
    echo "▶︎ $name ($destination)"
    xcodebuild test \
        -scheme "$(package_scheme)" \
        -destination "$destination" \
        -derivedDataPath "$DERIVED" \
        -resultBundlePath "$bundle" \
        -skipPackagePluginValidation \
        -quiet \
        "$@"
}

test_macos() {
    run_tests "tests-macOS" "platform=macOS,arch=$(uname -m)" -skip-testing:LumenUITests/PerformanceTests
}

test_ios() {
    local udid
    udid="$(ios_simulator)"
    run_tests "tests-iOS" "platform=iOS Simulator,id=$udid" -skip-testing:LumenUITests/PerformanceTests
}

perf() {
    run_tests "performance-macOS" "platform=macOS,arch=$(uname -m)" \
        -configuration Release ENABLE_TESTABILITY=YES \
        -only-testing:LumenUITests/PerformanceTests
    echo "GPU time table: open $RESULTS/performance-macOS.xcresult, test testGPUTimePerControl, attachment 'GPU time per control'."
}

demo() {
    if [ ! -f Demo/LumenDemo.xcodeproj/project.pbxproj ]; then
        echo "Demo/LumenDemo.xcodeproj not found (is it ignored by .gitignore?), skipping."
        return
    fi
    for destination in "generic/platform=iOS Simulator" "generic/platform=macOS"; do
        echo "▶︎ demo ($destination)"
        xcodebuild build \
            -project Demo/LumenDemo.xcodeproj \
            -scheme LumenDemo \
            -destination "$destination" \
            -derivedDataPath "$DERIVED" \
            -skipPackagePluginValidation \
            -quiet \
            CODE_SIGNING_ALLOWED=NO
    done
    echo "▶︎ UIKit demo (generic/platform=iOS Simulator)"
    xcodebuild build \
        -project Demo/LumenUIKitDemo/LumenUIKitDemo.xcodeproj \
        -scheme LumenUIKitDemo \
        -destination "generic/platform=iOS Simulator" \
        -derivedDataPath "$DERIVED" \
        -skipPackagePluginValidation \
        -quiet \
        CODE_SIGNING_ALLOWED=NO
}

case "${1:-all}" in
    test-macos) test_macos ;;
    test-ios)   test_ios ;;
    perf)       perf ;;
    demo)       demo ;;
    all)        test_macos; test_ios; demo; perf ;;
    *)          echo "usage: $0 [test-macos|test-ios|perf|demo|all]"; exit 2 ;;
esac
