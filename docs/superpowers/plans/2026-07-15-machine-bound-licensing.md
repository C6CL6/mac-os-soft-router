# Machine-Bound Licensing Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace shared-secret licenses with P-256 signed, machine-bound licenses while preserving each Mac's one-time unused trial days.

**Architecture:** A new `LicenseCore` target owns deterministic request/license formats and cryptographic verification. The app supplies machine identity and Keychain persistence; a separate `LicenseIssuer` executable owns private-key setup, backup, and signing.

**Tech Stack:** Swift 5.9, SwiftUI, CryptoKit, Security, IOKit, SwiftPM, XCTest

## Global Constraints

- Work only on `machine-bound-licensing`; preserve `paid-release-hardened`.
- Reject legacy `MOSR-...` licenses.
- Never store the private key in source, Git, App resources, or command arguments.
- Trial use is measured in UTC natural days and capped at 15.
- Do not push GitHub or deploy Netlify.

---

### Task 1: Shared signed license format

**Files:**
- Create: `Sources/LicenseCore/LicenseModels.swift`
- Create: `Sources/LicenseCore/LicenseCodec.swift`
- Create: `Tests/LicenseCoreTests/LicenseCodecTests.swift`
- Modify: `Package.swift`

**Interfaces:**
- Produces: `LicensePlan`, `LicenseRequestPayload`, `SignedLicensePayload`, `LicenseCodec`.
- `LicenseCodec.sign(_:privateKey:) -> String`
- `LicenseCodec.verify(_:publicKey:) throws -> SignedLicensePayload`

- [ ] Write failing tests for sign/verify, tampering, old format rejection and request round trips.
- [ ] Add the `LicenseCore` target and deterministic sorted-key JSON/base64url codec.
- [ ] Implement P-256 DER signature creation and verification.
- [ ] Run `swift test --filter LicenseCodecTests` and confirm green.

### Task 2: Machine identity and Keychain persistence

**Files:**
- Create: `Sources/MacMiniVPNGatewayApp/Services/MachineIdentity.swift`
- Create: `Sources/MacMiniVPNGatewayApp/Services/LicensePersistence.swift`
- Create: `Tests/MacMiniVPNGatewayAppTests/LicensePersistenceTests.swift`

**Interfaces:**
- Produces: `MachineIdentity.currentCode() -> String`.
- Produces: `LicensePersistence` with `trialStartDate` and `licenseKey`.
- Produces: `KeychainLicensePersistence` and `InMemoryLicensePersistence` test implementation.

- [ ] Write failing tests for stable hashed machine-code formatting and persistence round trips.
- [ ] Implement SHA-256 machine code generation from `IOPlatformUUID`.
- [ ] Implement generic-password Keychain reads/writes scoped by machine code.
- [ ] Verify persistence tests pass.

### Task 3: App trial and activation service

**Files:**
- Rewrite: `Sources/MacMiniVPNGatewayApp/Services/LicenseService.swift`
- Modify: `Sources/MacMiniVPNGatewayApp/Stores/LicenseStore.swift`
- Modify: `Tests/MacMiniVPNGatewayAppTests/LicenseServiceTests.swift`
- Create: `Sources/MacMiniVPNGatewayApp/Configuration/LicensePublicKey.swift`

**Interfaces:**
- `LicenseService.authorizationRequest(now:) -> String`
- `LicenseState.trialDaysUsed` and `trialDaysRemaining`.
- `LicenseService.activate(key:now:)` verifies signature, machine, and expiry.

- [ ] Replace old tests with failing tests for natural-day trial use, remaining-day calculation, machine mismatch, expiry, tampering and legacy rejection.
- [ ] Migrate legacy trial start from UserDefaults into Keychain when Keychain is empty.
- [ ] Ignore legacy stored expiry and old license keys.
- [ ] Implement signed-license state and request generation.
- [ ] Run all app license tests.

### Task 4: Private-key issuer and encrypted backup

**Files:**
- Create: `Sources/LicenseIssuer/main.swift`
- Create: `Sources/LicenseIssuer/IssuerKeyStore.swift`
- Create: `Sources/LicenseIssuer/LicenseIssuance.swift`
- Create: `Tests/LicenseIssuerTests/LicenseIssuanceTests.swift`
- Create: `script/setup_license_signing.sh`
- Rewrite: `script/generate_license_key.sh`
- Create: `script/issue_license.sh`
- Modify: `Package.swift`

**Interfaces:**
- `LicenseIssuer setup --backup <path> --public-key-source <path>`.
- `LicenseIssuer issue --plan <plan> --request <request>`.
- `LicenseIssuance.issue(...)` adds remaining trial only for first purchase and extends active licenses.

- [ ] Write failing tests for 5-used-days/100-day quarter, exhausted-trial/90-day quarter, and active-license renewal.
- [ ] Implement private-key Keychain storage and AES-GCM backup with one-time recovery key.
- [ ] Implement setup and issue commands without exposing private key material.
- [ ] Replace the legacy generator script with an explanatory failure and route issuance through `issue_license.sh`.
- [ ] Run issuer tests.

### Task 5: User-facing authorization workflow

**Files:**
- Modify: `Sources/MacMiniVPNGatewayApp/Views/LicenseView.swift`
- Modify: `README.md`
- Test: `Tests/MacMiniVPNGatewayAppTests/PublicBuildSurfaceTests.swift`

**Interfaces:**
- Consumes: `LicenseStore.machineCode`, trial usage, and `authorizationRequestCode`.
- Produces: copy-machine-code and copy-request actions.

- [ ] Add failing source-surface checks for machine code and authorization request controls.
- [ ] Add the compact machine/trial panel and clipboard actions.
- [ ] Document customer and owner issuance flows.
- [ ] Verify UI surface tests and Swift build.

### Task 6: Production key and release verification

**Files:**
- Generate: `/Volumes/长城/codex练习/mac-os-soft-router-license-private/license-private.backup`
- Generate: `Sources/MacMiniVPNGatewayApp/Configuration/LicensePublicKey.swift`

**Interfaces:**
- Produces the production public key embedded in the app and owner-only private key in Keychain.

- [ ] Run setup once and record the displayed recovery key outside the project.
- [ ] Generate a real request and 90-day test license; activate it in tests with the production public key.
- [ ] Run default and internal full test suites.
- [ ] Build release and confirm no legacy shared secret or admin UI occurs in the public binary.
- [ ] Commit source changes without private material.
- [ ] Rebuild Developer ID App/PKG/DMG, notarize, staple, and verify Gatekeeper.
