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

- Each Mac receives one **15-day free trial**, persisted in the login Keychain.
- Trial usage is counted by natural day. Reinstalling the app does not restart
  the trial under normal use.
- After trial expiry, gateway control actions are locked until a valid license
  key is entered.
- Licenses are bound to the Mac machine code and signed with the owner's private
  key. The app contains only the matching public key.
- Read-only status, diagnostics, logs, and help remain visible.
- Public builds do not expose an administrator switch and ignore billing-gate
  overrides left by older versions.

Paid plans:

| Plan | Price | Duration |
|---|---:|---:|
| `ten` | 4.8 yuan | 10 days |
| `month` | 9.8 yuan | 30 days |
| `quarter` | 19.8 yuan | 90 days |
| `year` | 59.8 yuan | 365 days |

### Issue A License

The customer opens **授权**, then sends the value copied by **复制授权申请码**.
Issue the purchased plan on the owner's Mac:

```bash
./script/issue_license.sh quarter 'MOSRREQ1....'
```

The customer enters the returned `MOSR2...` license in the app's **授权** page.
The old `MOSR-...` shared-secret license format is intentionally unsupported.

For a first purchase, the issued duration is:

`paid plan days + unused portion of the one-time 15-day trial`

For example, a 90-day purchase after 5 trial days produces 100 days. An active
paid-license renewal extends from its current expiry and receives no additional
trial bonus. The issuer also keeps a machine-code ledger in the owner's login
Keychain, so removing an existing license from a customer Mac cannot grant the
same device a second trial bonus.

### Signing Key

The production signing private key is stored in the owner's login Keychain. Its
encrypted recovery backup is outside this repository:

`/Volumes/长城/codex练习/mac-os-soft-router-license-private/license-private.backup`

Keep the one-time recovery code separately. Never send the private key, backup,
or recovery code to a customer. `script/generate_license_key.sh` is retained only
to report that the legacy generator has been disabled.

### Internal Owner Build

The administrator billing switch is compiled only into explicit internal builds.
Run an internal development build with:

```bash
swift run -Xswiftc -DINTERNAL_BUILD MacMiniVPNGatewayApp
```

In that build, the `启用收费限制` switch appears on the app **授权** page and
macOS **Settings** window. Default builds and release builds omit this UI and
force billing enforcement on. Do not distribute an internal build to customers.

## Local Test Payment Environment

The `test-payment-environment` branch contains a localhost-only simulated
checkout. It never creates a real charge and does not use the production
license-signing key.

Initialize the independent test key once:

```bash
./script/setup_test_payment_key.sh
```

Start the mock service in one terminal:

```bash
./script/run_test_payment_server.sh
```

Then build and open the test-payment app:

```bash
./script/build_and_run_test_payment.sh
```

The app creates an order, opens `http://127.0.0.1:8787` in the browser, polls
the order, and automatically activates the test license after **模拟付款成功** is
clicked. Test licenses and trial state use a separate Keychain service and
cannot overwrite the production app's license state.

See `docs/TEST_PAYMENT_GUIDE.md` for complete success, failure, cancellation,
restart, and troubleshooting checks. `script/release.sh` refuses to run when
`TEST_PAYMENT` is enabled.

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

`script/release.sh` never passes `INTERNAL_BUILD`; its output is always the
public paid build.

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
