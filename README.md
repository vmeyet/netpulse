# NetPulse

Your internet speed and the health of the services you depend on, one click away in the macOS menu bar.

<p align="center">
  <img src="docs/screenshot.png" alt="NetPulse dropdown: live download speed with peak and data used, and a list of services with green status dots" width="320">
</p>

## Features

- **Live download speed.** Open the dropdown and the test starts: current Mbps, a live bar, peak speed and data used. Close it and the test stops. The last reading stays in the menu bar.
- **Service status at a glance.** A green, orange, red or gray dot for each service. Comes with GitLab, Sentry, Claude, Slack and Google Cloud.
- **Add any status page.** Click **+** and paste a status page URL. NetPulse detects the provider for you:
  - Atlassian Statuspage
  - status.io
  - Instatus
  - Slack and Google Cloud
- **Click a service** to open its status page. Right-click to open the product site or remove it.

## Install

Requirements: macOS 13+.

1. Download `NetPulse-<version>.dmg` from [Releases](https://github.com/vmeyet/netpulse/releases).
2. Open it and drag **NetPulse** to **Applications**.
3. First launch: the app is not notarized, so macOS blocks it. Go to **System Settings → Privacy & Security** and click **Open Anyway**. Or run:

   ```sh
   xattr -dr com.apple.quarantine /Applications/NetPulse.app
   ```

### Build from source

Requirements: Swift 5.9+ (Xcode or the command line tools).

> If the build fails with `external macro implementation type 'SwiftUIMacros.StateMacro' could not be found`, your command line tools use an SDK whose SwiftUI macros they don't ship. Install Xcode, or point to an older SDK: `SDKROOT=$(xcrun --show-sdk-path --sdk macosx26.5) ./install.sh`.

```sh
./install.sh
```

This builds a release, copies `NetPulse.app` to `/Applications` and launches it. Pass another folder to install elsewhere: `./install.sh ~/Applications`.

`./scripts/package-dmg.sh` builds the DMG into `dist/`. The version comes from `git describe --tags`, or set `VERSION`. Set `DEVELOPER_ID` to sign with a Developer ID, and `NOTARY_PROFILE` (a `notarytool` keychain profile) to notarize.

### Release

Tag and push: `git tag v1.2.0 && git push origin v1.2.0`. The release workflow builds the DMG and attaches it to a GitHub Release.

The icon source is `Resources/AppIcon.svg`. After editing it, run `./scripts/make-icon.sh` and commit `Resources/AppIcon.icns`.

## Configure

Services live in `~/.config/netpulse/services.json`. The app writes it when you add or remove a service, and you can edit it by hand:

```json
[
  {
    "endpoint": "https://status.sentry.io/api/v2/status.json",
    "name": "Sentry",
    "provider": "statuspage",
    "site": "https://sentry.io",
    "statusPage": "https://status.sentry.io"
  }
]
```

`provider` is one of `statuspage`, `statusio`, `instatus`, `slack`, `googleCloud`. If the file can't be read, NetPulse moves it to `services.json.broken` and starts from the defaults, so your edits are never lost.

## How it works

- **Speed:** 6 parallel downloads from Cloudflare's speed endpoint, sampled every 0.2 s and smoothed. The first second (TCP ramp-up) is left out of the reading.
- **Status:** each service's public status API is polled when the dropdown opens.

## Privacy & notes

- **No tracking, no analytics.** NetPulse only talks to the services below.
- **Favicons come from DuckDuckGo** (`icons.duckduckgo.com`), so the hosts of the services you track are sent to it.
- **The speed test uses real bandwidth.** It downloads from Cloudflare's undocumented `speed.cloudflare.com/__down` endpoint, which may change or stop working. Each test stops after 15 seconds or 400 MB, or sooner when you close the dropdown, so mind metered connections.
- **Cloudflare can rate-limit you.** After too much data in a short window it refuses tests for about an hour. NetPulse then stops, keeps the last reading and shows `Rate-limited · retry in N min` instead of testing again.

## License

[MIT](LICENSE) © 2026 Vivien Meyet
