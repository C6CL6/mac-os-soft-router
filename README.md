# Mac OS软路由 App

Native macOS manager for the existing Mac OS软路由 runtime.

## Runtime Targets

For local development on this Mac, the app falls back to:

`/Volumes/长城/codex练习/mac-mini-anycast-gateway`

For installed distribution on another Mac, the installer places the runtime at:

`/Library/Application Support/Mac Mini VPN Gateway/runtime`

The app prefers the installed distribution path when it exists. It does not
rename or migrate the current local runtime directory.

## Local Build

```bash
./script/build_and_run.sh --verify
```

## Local Installer Package

Build the app first:

```bash
./script/build_and_run.sh --package
```

Then create a local unsigned installer package:

```bash
./script/package_installer.sh
```

The unsigned pkg is useful for local inspection only:

`dist/Mac OS软路由-unsigned.pkg`

## Local / Internal DMG-PKG Build

While Apple notarization is pending, build a local installer bundle:

```bash
./script/build_local_distribution.sh
```

This creates:

- `dist/local/Mac OS软路由.pkg` when Developer ID certificates are available
- `dist/local/Mac OS软路由.dmg`
- `dist/local/MacOSSoftRouter-Local.dmg`
- `dist/local/README-LOCAL-INSTALL.txt`

Use this for this Mac or trusted internal testing. It is not a public release
until Apple notarization is accepted and stapled.

## Offsite Paid Edition

This branch includes a first paid-edition gate for offsite distribution.

Commercial behavior:

- First launch starts a **15-day free trial**.
- After trial expiry, gateway control actions are locked until a valid license
  key is entered.
- Read-only status, diagnostics, logs, and help remain visible.
- The owner can disable the paid gate locally through the administrator switch.

Paid plans:

| Plan | Price | Duration |
|---|---:|---:|
| `ten` | 4.8 yuan | 10 days |
| `month` | 9.8 yuan | 30 days |
| `quarter` | 19.8 yuan | 90 days |
| `year` | 59.8 yuan | 365 days |

Generate a license key after offsite payment:

```bash
./script/generate_license_key.sh month
./script/generate_license_key.sh year 2026-07-09
```

The customer enters the generated key in the app's **授权** page.

### Administrator Billing Switch

The app has an owner/admin switch:

- Location: app **授权** page and macOS **Settings** window.
- Label: `启用收费限制`.
- On: trial/license rules are enforced.
- Off: this Mac is manually allowed, even after the trial expires.

This is useful for your own machine, demos, internal testing, customer support,
or manually giving someone temporary access.

## Public Release

A public release needs Apple Developer certificates and notarization credentials.

Required environment:

```bash
export DEVELOPER_ID_APPLICATION="Developer ID Application: Name (TEAMID)"
export DEVELOPER_ID_INSTALLER="Developer ID Installer: Name (TEAMID)"
export NOTARYTOOL_PROFILE="a-tube-notary"
```

Create the notarytool keychain profile once:

```bash
./script/store_notary_credentials.example.sh
```

After replacing the example values, build the signed and notarized release:

```bash
./script/release.sh
```

The release script creates:

- `dist/Mac OS软路由.app`
- `dist/Mac OS软路由.pkg`
- `dist/Mac OS软路由.dmg`

It signs the app with hardened runtime, signs the installer package, submits the
pkg and dmg to Apple notarization, staples tickets, and runs Gatekeeper checks.

## Artifacts

- `dist/Mac OS软路由.app`
- `dist/Mac OS软路由.dmg`
- `dist/Mac OS软路由.pkg` when built through `script/release.sh`

Local builds may be ad-hoc signed or Developer ID signed without notarization.
Other Macs may still show Gatekeeper warnings unless `script/release.sh`
finishes notarization and stapler validation.

## Safety

Status refresh is read-only. Start, stop, install auto start, and uninstall auto
start ask for macOS administrator authorization because they call the existing
gateway scripts that modify networking or launchd state.
