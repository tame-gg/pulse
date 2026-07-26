# Contributing to Pulse

Thanks for helping make Pulse better.

## Principles

- **Apple Silicon only** — do not add Intel compatibility paths
- Prefer native Swift / SwiftUI / IOKit APIs
- Keep the app lightweight — avoid heavy dependencies
- Prefer clarity over feature sprawl

## Setup

1. Apple Silicon Mac with Xcode 15+
2. `brew install xcodegen`
3. `python3 Scripts/generate_icons.py`
4. `xcodegen generate && open Pulse.xcodeproj`

## Workflow

1. Fork and create a branch
2. Make focused changes
3. Add or update unit tests when behavior changes
4. Run `Scripts/test.sh`
5. Open a pull request with a clear summary and test plan

## Code style

- Match existing naming and file organization
- Keep sensor sampling efficient (no busy loops)
- Hide unavailable hardware controls instead of showing broken UI
- Document any SMC key assumptions in code comments

## Reporting issues

Include:

- Mac model (`system_profiler SPHardwareDataType`)
- Chip (M1/M2/M3/M4…)
- macOS version
- Pulse version
- Steps to reproduce
