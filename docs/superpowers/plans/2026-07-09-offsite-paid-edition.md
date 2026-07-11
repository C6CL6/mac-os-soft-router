# Offsite Paid Edition Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the first offsite paid edition of Mac OS soft router with a 15-day trial, license activation gate, and Developer ID distribution workflow.

**Architecture:** Keep the existing SwiftUI app as a manager around the installed pf/launchd runtime. Add a local licensing layer that controls paid operations, plus an operator script for generating time-limited license keys after offsite payment.

**Tech Stack:** Swift 5.9, SwiftUI, XCTest, Foundation, CryptoKit SHA256, existing PKG/DMG release scripts.

## Global Constraints

- Do not route the full product through Mac App Store.
- Keep the full soft-router runtime in the Developer ID / PKG distribution path.
- Trial period is 15 days.
- Paid plans are 4.8 yuan / 10 days, 9.8 yuan / 30 days, 19.8 yuan / 90 days, and 59.8 yuan / year.
- Keep new project files under `/Volumes/长城/codex练习`.
- Preserve the existing working gateway runtime behavior.

---

### Task 1: Local License Core

**Files:**
- Create: `Sources/MacMiniVPNGatewayApp/Services/LicenseService.swift`
- Test: `Tests/MacMiniVPNGatewayAppTests/LicenseServiceTests.swift`

**Interfaces:**
- Produces: `LicensePlan`, `LicenseState`, `LicenseService`, `LicenseKeyGenerator`
- Consumes: `UserDefaults`, `Date`, `CryptoKit.SHA256`

- [x] **Step 1: Write license service tests**

Cover first-launch trial, trial expiry, valid key activation, and invalid key rejection.

- [x] **Step 2: Implement license service**

Implement deterministic local license keys in the form `MOSR-PLAN-YYYYMMDD-CHECKSUM`. Store trial start and license expiry in user defaults.

- [x] **Step 3: Run tests**

Run: `swift test`
Expected: all tests pass.

### Task 2: License UI Gate

**Files:**
- Create: `Sources/MacMiniVPNGatewayApp/Stores/LicenseStore.swift`
- Create: `Sources/MacMiniVPNGatewayApp/Views/LicenseView.swift`
- Modify: `Sources/MacMiniVPNGatewayApp/App/MacMiniVPNGatewayApp.swift`
- Modify: `Sources/MacMiniVPNGatewayApp/Views/ContentView.swift`
- Modify: `Sources/MacMiniVPNGatewayApp/Views/SettingsView.swift`

**Interfaces:**
- Consumes: `LicenseService.currentState(now:)`, `LicenseService.activate(key:now:)`
- Produces: app-level license state and paid-operation gate

- [x] **Step 1: Add observable license store**

Expose `state`, `licenseKeyInput`, `activationMessage`, `refresh()`, `activate()`, and `startTrialIfNeeded()`.

- [x] **Step 2: Add license view**

Show trial/paid status, plan prices, activation input, and local machine code.

- [x] **Step 3: Gate paid operations**

Disable start/stop/install/uninstall and device allow/block actions when the trial is expired and no valid license exists.

- [x] **Step 4: Run tests**

Run: `swift test`
Expected: all tests pass.

### Task 3: Offsite Operator Tooling

**Files:**
- Create: `script/generate_license_key.sh`
- Modify: `README.md`
- Modify: `script/release.sh`

**Interfaces:**
- Consumes: plan IDs `ten`, `month`, `quarter`, `year`
- Produces: license keys for manual sale fulfillment

- [x] **Step 1: Add key generator script**

Script accepts a plan ID and optional start date, then prints the license key and expiry date.

- [x] **Step 2: Document offsite sales flow**

Document payment, key delivery, trial behavior, and release credentials required for Developer ID distribution.

- [x] **Step 3: Validate packaging guardrails**

Run existing release script in dry/failure mode and keep fail-fast credential checks.

### Task 4: Final Verification

**Files:**
- No new files.

**Interfaces:**
- Consumes: all previous tasks.

- [x] **Step 1: Run test suite**

Run: `swift test`
Expected: all tests pass.

- [x] **Step 2: Build app bundle locally**

Run: `./script/build_and_run.sh --package`
Expected: local app/package artifacts are produced.

- [x] **Step 3: Check git status**

Confirm only intended paid-edition files changed.
