# Mac Mini VPN Gateway App

Native macOS manager for the existing Mac Mini VPN Gateway runtime.

## Runtime Target

By default the app manages:

`/Volumes/长城/codex练习/mac-mini-anycast-gateway`

It does not rename or migrate that directory.

## Local Build

```bash
./script/build_and_run.sh --verify
```

## Artifacts

- `dist/Mac Mini VPN Gateway.app`
- `dist/Mac Mini VPN Gateway.dmg`

The app is ad-hoc signed for local use, but it is not Apple-notarized. Other
Macs may still show Gatekeeper warnings.

## Safety

Status refresh is read-only. Start, stop, install auto start, and uninstall auto
start ask for macOS administrator authorization because they call the existing
gateway scripts that modify networking or launchd state.
