# Mac Mini VPN Gateway App

Native macOS manager for the existing Mac Mini VPN Gateway runtime.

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

`dist/Mac Mini VPN Gateway-unsigned.pkg`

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

- `dist/Mac Mini VPN Gateway.app`
- `dist/Mac Mini VPN Gateway.pkg`
- `dist/Mac Mini VPN Gateway.dmg`

It signs the app with hardened runtime, signs the installer package, submits the
pkg and dmg to Apple notarization, staples tickets, and runs Gatekeeper checks.

## Artifacts

- `dist/Mac Mini VPN Gateway.app`
- `dist/Mac Mini VPN Gateway.dmg`
- `dist/Mac Mini VPN Gateway.pkg` when built through `script/release.sh`

The app is ad-hoc signed for local use, but it is not Apple-notarized. Other
Macs may still show Gatekeeper warnings unless `script/release.sh` is run with
valid Developer ID certificates and notarization credentials.

## Safety

Status refresh is read-only. Start, stop, install auto start, and uninstall auto
start ask for macOS administrator authorization because they call the existing
gateway scripts that modify networking or launchd state.
