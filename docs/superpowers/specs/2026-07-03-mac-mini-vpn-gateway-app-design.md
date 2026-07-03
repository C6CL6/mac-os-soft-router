# Mac Mini VPN Gateway App Design

## Scope

Build a native macOS app that manages the existing Mac Mini VPN Gateway scripts.
The first version does not migrate, rename, or rewrite the running gateway
installation at:

`/Volumes/长城/codex练习/mac-mini-anycast-gateway`

The app project itself lives at:

`/Volumes/长城/codex练习/mac-mini-vpn-gateway-app`

## Goals

- Provide a double-clickable macOS app for gateway status and operations.
- Show the current gateway configuration, route, IPv4 forwarding, pf NAT status,
  and recent log output.
- Run existing scripts for start, stop, status, install launchd, and uninstall
  launchd.
- Use explicit administrator authorization for operations that modify system
  networking or launchd state.
- Keep the current home network setup stable by avoiding automatic migration.

## Non-Goals

- No automatic rename from `mac-mini-anycast-gateway` to
  `mac-mini-vpn-gateway` in version 1.
- No replacement of the existing shell scripts.
- No background network daemon inside the app.
- No silent system configuration changes.
- No App Store distribution target.

## Architecture

The app is a SwiftUI macOS app built as a Swift Package executable and staged as
a local `.app` bundle during build.

Main units:

- `App`: app entry point and activation policy.
- `Views`: status dashboard, action controls, log panel, and settings surface.
- `Models`: parsed gateway status and command result models.
- `Services`: process execution, administrator command execution, and gateway
  script adapter.
- `Stores`: observable app state for status, logs, busy state, and configured
  gateway path.

## Gateway Integration

The app calls these existing scripts:

- `bin/status.sh`
- `bin/start.sh`
- `bin/stop.sh`
- `bin/install-launchd.sh`
- `bin/uninstall-launchd.sh`

Default gateway path:

`/Volumes/长城/codex练习/mac-mini-anycast-gateway`

The path is configurable in settings but defaults to the current verified
runtime directory.

## Permissions

Read-only status uses normal process execution first.

Privileged operations use AppleScript administrator escalation:

`do shell script "<command>" with administrator privileges`

This keeps version 1 practical without shipping a privileged helper tool. A
future version can replace this with SMAppService or a dedicated helper if the
project needs stronger operational polish.

Privileged actions:

- Start gateway
- Stop gateway
- Install launchd service
- Uninstall launchd service

## User Interface

The main window uses a compact utility dashboard:

- Status summary: gateway path, LAN IP, LAN CIDR, VPN route interface, IPv4
  forwarding, pf anchor status.
- Action toolbar: refresh, start, stop.
- Launchd section: install service, uninstall service.
- Log panel: recent output from the gateway log and command output.
- Settings: gateway directory path.

The UI must clearly show command success or failure and display the smallest
useful error message.

## Error Handling

- Missing gateway directory: show a clear error and disable mutating actions.
- Missing script: show the exact missing script path.
- Permission denied or cancelled authorization: report cancellation without
  treating it as a gateway failure.
- VPN not connected: surface the existing script error, especially when route
  detection does not find a `utun*` interface.
- Partial status visibility: show available fields and mark restricted pf
  details as requiring administrator permission.

## Build And Run

The project includes:

- `script/build_and_run.sh`
- `.codex/environments/environment.toml`

The script builds the Swift package, stages `dist/Mac Mini VPN Gateway.app`, and
can verify launch with a process check.

## Distribution

The first deliverable is an unsigned local `.app` bundle in `dist/`.

If local build succeeds, create a simple `.dmg` containing the app. Gatekeeper
may still warn on other Macs because this is not notarized. For the owner's Mac
mini, direct local execution is the primary target.

## Test Plan

- Build the Swift package.
- Stage the `.app` bundle.
- Launch the app.
- Verify the process exists.
- Run status refresh without modifying network state.
- Do not run start, stop, install, or uninstall automatically during build
  verification.

