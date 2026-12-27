# Testing Guide

This project consists of a macOS SwiftUI app (**SwiftUMLStudio**) and a core logic framework (**SwiftUMLBridge**). Each is tested separately.

## Summary

| Component | Test Framework | How to Run | Notes |
| :--- | :--- | :--- | :--- |
| **SwiftUMLBridge** | Swift Testing | `cd SwiftUMLBridge && xcrun swift test` | **Primary** location for parsing and generation logic. |
| **App Unit/Integration** | Swift Testing | Xcode / `xcodebuild test` | App-specific wiring and SwiftData. |
| **App UI** | XCTest | Xcode / `xcodebuild test` | End-to-end UI flows. |

---

## 1. SwiftUMLBridge (Logic Framework)

The core logic for parsing Swift and generating PlantUML/Mermaid diagrams lives in the `SwiftUMLBridge` package.

### Why run via CLI?
The app's scheme doesn't include the package's test targets, so `xcodebuild test -scheme SwiftUMLStudio` doesn't run them. The generators do run in the app's test host, where `sourcekitd` no longer hangs: `DiagramGenerationPipelineTests` runs them there. What `sourcekitd` returns is tested in the package.

**Run these tests using the Swift Package Manager:**
```bash
cd SwiftUMLBridge
xcrun swift test
```

---

## 2. SwiftUMLStudio (App)

### Unit & Integration Tests
Located in `SwiftUMLStudioTests`. These use **Swift Testing**.

**Known Issues & Workarounds:**
*   **SwiftData:** Tests use an in-memory store, `PersistenceController(inMemory: true)`. Keep the controller in a property or variable for the whole test: `DiagramViewModel` holds only its context, and saving after the controller is gone crashes the test host.

### UI Tests
Located in `SwiftUMLStudioUITests`. These use **XCTest** (required for UI automation).

---

## 3. Running All App Tests via CLI

To run the app-target tests (Unit + UI) from the command line:

```bash
xcodebuild test \
  -scheme SwiftUMLStudio \
  -destination 'platform=macOS,arch=arm64' \
  -parallel-testing-enabled NO
```
*(Note: Parallel testing is disabled to provide clearer logs in case of SwiftData or MainActor conflicts.)*
