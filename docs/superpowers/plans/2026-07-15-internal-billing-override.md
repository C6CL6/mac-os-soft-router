# Internal Billing Override Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Remove billing override controls from public builds while preserving them in explicitly flagged internal builds.

**Architecture:** A compile-time `INTERNAL_BUILD` flag feeds one `BuildConfiguration` capability. License enforcement and both SwiftUI entry points consume that capability so public builds ignore stale overrides and internal builds retain the existing control.

**Tech Stack:** Swift 5.9, SwiftUI, SwiftPM, XCTest

## Global Constraints

- Preserve `offsite-paid-edition`; all changes live on `paid-release-hardened`.
- Default and release builds are public builds with billing enforcement enabled.
- Only `-Xswiftc -DINTERNAL_BUILD` may enable the billing override.
- Do not push GitHub or deploy Netlify.

---

### Task 1: Enforce the build boundary in the license service

**Files:**
- Create: `Sources/MacMiniVPNGatewayApp/Configuration/BuildConfiguration.swift`
- Modify: `Sources/MacMiniVPNGatewayApp/Services/LicenseService.swift`
- Test: `Tests/MacMiniVPNGatewayAppTests/LicenseServiceTests.swift`

**Interfaces:**
- Produces: `BuildConfiguration.allowsBillingOverride: Bool`
- Consumes: `LicenseService.billingGateEnabled` and `setBillingGateEnabled(_:)`

- [ ] Add a test that stores `license.billingGateEnabled=false` and expects a default build to report `billingGateEnabled == false`; run it first to confirm the current insecure behavior.
- [ ] Change that expectation to `true` and verify the test fails before implementation.
- [ ] Add `BuildConfiguration.allowsBillingOverride`, returning `true` only under `#if INTERNAL_BUILD`.
- [ ] Make public builds return `true` from `billingGateEnabled` and ignore `setBillingGateEnabled`; keep existing storage behavior for internal builds.
- [ ] Run the focused default-build license tests and confirm they pass.
- [ ] Conditionalize the existing admin test so the internal build asserts the override works and the public build asserts it is rejected.

### Task 2: Remove both public UI entry points

**Files:**
- Modify: `Sources/MacMiniVPNGatewayApp/Views/LicenseView.swift`
- Modify: `Sources/MacMiniVPNGatewayApp/Views/SettingsView.swift`
- Test: `Tests/MacMiniVPNGatewayAppTests/PublicBuildSurfaceTests.swift`

**Interfaces:**
- Consumes: the `INTERNAL_BUILD` compile condition.
- Produces: public views without billing override controls; internal views retain them.

- [ ] Add a source-surface test that requires every `adminPanel` and billing toggle call site to be guarded by `#if INTERNAL_BUILD`; run it and verify failure.
- [ ] Wrap the license page `adminPanel` call and declaration in `#if INTERNAL_BUILD`.
- [ ] Wrap the settings page billing section in `#if INTERNAL_BUILD`.
- [ ] Run the focused source-surface test and confirm it passes.

### Task 3: Verify both products and document internal use

**Files:**
- Modify: `README.md`

**Interfaces:**
- Consumes: `INTERNAL_BUILD`.
- Produces: exact internal build commands for the owner.

- [ ] Document `swift build -Xswiftc -DINTERNAL_BUILD` and state that `script/release.sh` remains public-only.
- [ ] Run `swift test` and confirm all public-build tests pass.
- [ ] Run `swift test -Xswiftc -DINTERNAL_BUILD` and confirm all internal-build tests pass.
- [ ] Run `swift build -c release` and `swift build -Xswiftc -DINTERNAL_BUILD`.
- [ ] Inspect the diff and commit the hardened billing changes on `paid-release-hardened` without pushing.
