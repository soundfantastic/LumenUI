# Contributing to LumenUI

## Requirements

- Xcode 16 or later.
- Swift 6 (the package builds in Swift 6 language mode with strict concurrency).
- Deployment targets: iOS 17 and macOS 14.

## Running tests

```sh
scripts/ci.sh test-macos   # unit, shader and render tests on macOS
scripts/ci.sh test-ios     # the same on the newest available iPhone simulator
scripts/ci.sh all          # everything: both test runs, the demo builds and perf
```

Result bundles go to `build/results/` (open them in Xcode). Performance tests
run only via `scripts/ci.sh perf`.

## Running the demos

Both demos live under `Demo/`: the SwiftUI demo `Demo/LumenDemo` and the UIKit
demo `Demo/LumenUIKitDemo`. Open `Demo/LumenDemos.xcworkspace` to have both at
once; Xcode can't load the package in two separate project windows.

```sh
scripts/ci.sh demo   # builds both for the iOS Simulator; the SwiftUI demo also for macOS
```

The UIKit demo is iOS-only; it does not build for macOS.

## Snapshots

The snapshot tests compare every control with a reference picture under
`Tests/LumenUITests/__Snapshots__`; see the
[__Snapshots__ README](Tests/LumenUITests/__Snapshots__/README.md). Do not
re-record, edit or delete snapshots except as that README describes. Controls
must look and move exactly as before.

## Conventions

- One control per file.
- Every file with platform code has an `#if canImport(UIKit)` part and an
  AppKit part; both must compile, because the checks build for macOS and for
  the iOS simulator.
- Public API stays source compatible; new public API gets a `///` comment in
  the style of the file.
- No third-party code.

## Issues and pull requests

Open issues and pull requests on [GitHub](https://github.com/soundfantastic/LumenUI).

## License

Contributions are made under the MIT license, the same license as the project.