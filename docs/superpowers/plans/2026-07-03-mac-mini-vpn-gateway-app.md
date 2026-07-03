# Mac Mini VPN Gateway App Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a native macOS SwiftUI app that manages the existing Mac Mini VPN Gateway scripts without changing the current gateway installation.

**Architecture:** Use SwiftPM to build a SwiftUI macOS executable, then stage it into a local `.app` bundle. The app has a small process service for normal commands, an AppleScript administrator service for privileged commands, and an observable store that drives the dashboard.

**Tech Stack:** Swift 5.9+, SwiftUI, Foundation Process, AppleScript administrator escalation, SwiftPM, shell build script, hdiutil for optional DMG packaging.

---

## File Structure

- `Package.swift`: SwiftPM executable package.
- `Sources/MacMiniVPNGatewayApp/App/MacMiniVPNGatewayApp.swift`: app entry point and AppKit activation.
- `Sources/MacMiniVPNGatewayApp/Models/GatewayModels.swift`: command and status value types.
- `Sources/MacMiniVPNGatewayApp/Services/CommandRunner.swift`: regular process execution.
- `Sources/MacMiniVPNGatewayApp/Services/PrivilegedCommandRunner.swift`: AppleScript administrator execution.
- `Sources/MacMiniVPNGatewayApp/Services/GatewayService.swift`: script path validation and gateway command adapter.
- `Sources/MacMiniVPNGatewayApp/Stores/GatewayStore.swift`: observable UI state.
- `Sources/MacMiniVPNGatewayApp/Views/ContentView.swift`: main dashboard.
- `Sources/MacMiniVPNGatewayApp/Views/StatusCard.swift`: reusable compact status row/card.
- `Sources/MacMiniVPNGatewayApp/Views/SettingsView.swift`: gateway path settings.
- `Tests/MacMiniVPNGatewayAppTests/GatewayServiceTests.swift`: path and parsing tests.
- `script/build_and_run.sh`: build, stage, launch, and verify the `.app`.
- `.codex/environments/environment.toml`: Codex Run action.

## Task 1: Scaffold Package

**Files:**
- Create: `Package.swift`
- Create directories under `Sources/MacMiniVPNGatewayApp/`
- Create directories under `Tests/MacMiniVPNGatewayAppTests/`

- [ ] **Step 1: Create SwiftPM package manifest**

```swift
// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MacMiniVPNGatewayApp",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Mac Mini VPN Gateway", targets: ["MacMiniVPNGatewayApp"])
    ],
    targets: [
        .executableTarget(
            name: "MacMiniVPNGatewayApp",
            path: "Sources/MacMiniVPNGatewayApp"
        ),
        .testTarget(
            name: "MacMiniVPNGatewayAppTests",
            dependencies: ["MacMiniVPNGatewayApp"],
            path: "Tests/MacMiniVPNGatewayAppTests"
        )
    ]
)
```

- [ ] **Step 2: Run manifest validation**

Run: `swift package describe`

Expected: package description succeeds and lists executable product `Mac Mini VPN Gateway`.

## Task 2: Gateway Service Core

**Files:**
- Create: `Sources/MacMiniVPNGatewayApp/Models/GatewayModels.swift`
- Create: `Sources/MacMiniVPNGatewayApp/Services/CommandRunner.swift`
- Create: `Sources/MacMiniVPNGatewayApp/Services/PrivilegedCommandRunner.swift`
- Create: `Sources/MacMiniVPNGatewayApp/Services/GatewayService.swift`
- Test: `Tests/MacMiniVPNGatewayAppTests/GatewayServiceTests.swift`

- [ ] **Step 1: Add tests for path resolution and status parsing**

Tests verify default gateway path, script path construction, missing path validation, and route interface parsing from `status.sh` output.

- [ ] **Step 2: Implement command result and status models**

Define `CommandResult`, `GatewayStatus`, `GatewayScript`, and `GatewayValidationError`.

- [ ] **Step 3: Implement command runners**

`CommandRunner` runs `/bin/sh <script>` and captures stdout/stderr. `PrivilegedCommandRunner` runs AppleScript `do shell script` with administrator privileges.

- [ ] **Step 4: Implement gateway adapter**

`GatewayService` validates the gateway directory, maps scripts, runs status normally, and runs mutating commands through the privileged runner.

- [ ] **Step 5: Run tests**

Run: `swift test`

Expected: all service tests pass.

## Task 3: SwiftUI App UI

**Files:**
- Create: `Sources/MacMiniVPNGatewayApp/App/MacMiniVPNGatewayApp.swift`
- Create: `Sources/MacMiniVPNGatewayApp/Stores/GatewayStore.swift`
- Create: `Sources/MacMiniVPNGatewayApp/Views/ContentView.swift`
- Create: `Sources/MacMiniVPNGatewayApp/Views/StatusCard.swift`
- Create: `Sources/MacMiniVPNGatewayApp/Views/SettingsView.swift`

- [ ] **Step 1: Create app entry point**

Use `WindowGroup`, install an AppKit delegate, set activation policy to `.regular`, and activate on launch.

- [ ] **Step 2: Create observable store**

Store gateway path in `UserDefaults`, refresh status on launch, expose busy state, last command result, and actions.

- [ ] **Step 3: Build main dashboard**

Render status summary, command buttons, launchd controls, and recent log/status text.

- [ ] **Step 4: Build settings window**

Let the user edit the gateway directory path and reset to the default runtime directory.

- [ ] **Step 5: Build**

Run: `swift build`

Expected: executable builds without warnings that block launch.

## Task 4: Build, Run, And Package

**Files:**
- Create: `script/build_and_run.sh`
- Create: `.codex/environments/environment.toml`

- [ ] **Step 1: Add build script**

Script kills existing app process, runs `swift build`, stages `dist/Mac Mini VPN Gateway.app`, writes `Info.plist`, launches it, and supports `--verify`.

- [ ] **Step 2: Add Codex Run action**

Create `.codex/environments/environment.toml` pointing to `./script/build_and_run.sh`.

- [ ] **Step 3: Verify launch**

Run: `./script/build_and_run.sh --verify`

Expected: app launches and `pgrep -x "Mac Mini VPN Gateway"` succeeds.

- [ ] **Step 4: Create DMG**

Run: `hdiutil create -volname "Mac Mini VPN Gateway" -srcfolder "dist/Mac Mini VPN Gateway.app" -ov -format UDZO "dist/Mac Mini VPN Gateway.dmg"`

Expected: DMG exists under `dist/`.

## Task 5: Final Verification And Commit

**Files:**
- Modify all created files as needed.

- [ ] **Step 1: Run tests**

Run: `swift test`

Expected: pass.

- [ ] **Step 2: Run launch verification**

Run: `./script/build_and_run.sh --verify`

Expected: pass.

- [ ] **Step 3: Confirm artifacts**

Run: `find dist -maxdepth 1 -name '*.app' -o -name '*.dmg'`

Expected: both `.app` and `.dmg` are present.

- [ ] **Step 4: Commit**

Run:

```bash
git add .
git commit -m "Build macOS VPN gateway manager app"
```

