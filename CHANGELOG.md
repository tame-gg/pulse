# Changelog

All notable changes to Pulse will be documented in this file.

## [0.1.0] - 2026-07-25

### Added

- Initial Apple Silicon–only menu bar monitor
- Custom Pulse menu bar icon with CPU temperature and fan RPM
- Compact SwiftUI dashboard (CPU, Fan, GPU, Memory)
- Optional Battery, Network, and Storage modules
- Temperature units: Celsius, Fahrenheit, or both
- Fan capability detection with automatic / maximum / manual / curve modes when supported
- Built-in fan curve profiles: Silent, Balanced, Performance, Gaming
- Visual fan curve editor for custom profiles
- Optional alerts for CPU temperature, fan stop, memory pressure, battery temperature
- Launch at login
- GitHub Actions CI for arm64 build, test, and release packaging
- Homebrew cask formula scaffold
