# Reference images

One folder per platform and GPU (for example `macOS-Apple-M2-Pro`, `iOS-Simulator-Apple-iOS-simulator-GPU`), because GPUs rasterise slightly differently.

- A missing image is recorded on the first run and that test is skipped. Look at the new PNGs, then commit them.
- After an intended visual change, re-record by setting `LUMEN_RECORD_SNAPSHOTS=1` in the scheme's test environment variables (or `TEST_RUNNER_LUMEN_RECORD_SNAPSHOTS=1` with xcodebuild), run the tests once, and remove it again.
- When a comparison fails, the test report has the actual image, the reference and a difference image (changed pixels in red).
