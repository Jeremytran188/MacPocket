# MacPocket

MacPocket is a growing collection of everyday macOS utilities that share one place in your menu bar.

## Available tools

- **[Display controls](#display-controls)** let you work on an external monitor with your MacBook open and its built-in display off.
- **[Clipboard history](#clipboard-history)** lets you find and reuse copied text and images, including screenshots.
- **[Copy Text or QR Code](#copy-text-or-qr-code)** reads a selected part of your screen and copies the result as plain text.

## Get started

MacPocket requires an **Apple silicon MacBook running macOS 13 or later**.

**[Download MacPocket from GitHub Releases](https://github.com/Jeremytran188/MacPocket/releases/latest)**

1. Under **Assets**, download **MacPocket.dmg** and double-click it.
2. Drag **MacPocket** onto the **Applications** folder in the window, then eject the disk image.
3. Open **MacPocket** from Applications.

If the release only has a **MacPocket-<version>.zip**, double-click it and drag the extracted app into Applications. Skip the source code downloads.

### First launch

MacPocket is ad hoc signed and hasn't been notarized by Apple. If macOS says it can't verify the developer, first confirm you downloaded the app from the official release above and trust it. Then go to **System Settings → Privacy & Security**, scroll to **Security**, click **Open Anyway** for MacPocket and confirm. If macOS reports malware or a damaged app, stop and [review Apple's guidance](https://support.apple.com/en-us/102445).

Open the app to see the controls. Closing the window leaves the app running in the menu bar. Choose **Show Controls** to reopen it. To start the app when you sign in, enable **Open at Login** and approve it in System Settings if prompted.

## Display controls

1. Connect your monitor. In **System Settings → Displays**, set it to extend the desktop. Both the built-in display and at least one external display must be active and outside any mirror group.
2. Choose **Turn Off Built-in Display** in the controls or the menu bar.
3. Choose **Turn On Built-in Display** to restore it. The app also tries to restore the panel when the last extended display disconnects or you quit.

**Turn Off Automatically** is off by default. Enable it to switch off the built-in display whenever an extended display is available, including at launch. If you turn the panel back on manually, it stays on for the rest of that connection. Disconnect all extended displays and reconnect one to trigger automatic switching again. Disabling automatic mode also restores a panel the app switched off.

### If the screen stays dark

Reconnect the external monitor and choose **Turn On Built-in Display** or **Quit MacPocket**. If necessary, close and reopen the lid or restart your Mac.

Display switching relies on the private macOS [SkyLight API](https://github.com/calvincchan/displaytoggle), so support can vary by macOS version. Test manual switching and unplugging the monitor before enabling automatic mode.

## Copy Text or QR Code

### Use the macOS screenshot shortcut

1. In **Show Controls**, enable **Scan screenshots copied to the clipboard**. This is off by default and works with clipboard history off.
2. Press **Control + Command + Shift + 4** and drag over text or a QR code. macOS puts the screenshot on the clipboard.
3. Wait for the copy confirmation, then press **Command + V**. MacPocket replaces the screenshot with the recognized text or QR contents. If nothing is found, the screenshot stays on the clipboard. Copying something else cancels the pending result.

MacPocket needs no Screen Recording access for this option. To change the system shortcut, go to **System Settings → Keyboard → Keyboard Shortcuts → Screenshots** and edit the shortcut for copying a selected area to the clipboard.

This setting also applies to other screenshots copied to the clipboard, including full-screen captures. MacPocket checks for a recent macOS screenshot session or a screenshot tag in the image. Detection can miss untagged screenshots or pick up another image copied during capture. Turn the setting off when you want to paste screenshots as images.

### Use MacPocket’s direct capture shortcut

1. Press and release **Control + Option + T** or choose **Copy Text or QR Code** from the menu bar.
2. Drag the crosshair over the text or the entire QR code. Press **Escape** to cancel.
3. When you see the copy confirmation, press **Command + V** to paste. If nothing is recognized, the clipboard stays unchanged.

Only direct capture requires MacPocket to have Screen Recording access. Allow it in **System Settings → Privacy & Security** and reopen the app if prompted.

To set your own shortcut, open **Show Controls**, click **⌃⌥T** next to **Copy Text or QR Code**, then press your preferred combination. Use Control, Option, or Command with a letter, digit, symbol, or Space. You can add Shift. Press Escape to cancel. MacPocket remembers the shortcut independently of clipboard history. Click **Reset** to restore **Control + Option + T**.

### How recognition works

QR codes take priority over nearby text. MacPocket copies distinct QR values on separate lines and never opens links automatically. To copy a caption instead, select just the caption.

Recognition runs on your Mac. The clipboard option reads images in memory. Direct capture removes its temporary file after scanning. With clipboard history enabled, the original clipboard screenshot and the extracted text can both appear in history.

## Clipboard history

1. In **Show Controls**, enable **Keep clipboard history**. It's off by default.
2. Copy text or an image. For a screenshot, press **Command + Shift + Control + 3** for the full screen or **Command + Shift + Control + 4** and drag to select an area.
3. Press **Control + Option + V** anywhere or choose **Clipboard History** from the menu bar.
   Hover over a shortened text entry to see the original text in a tooltip.
4. Select a text entry or image thumbnail with a click or the arrow keys and Return. This puts the full text or original image back on the clipboard. Press **Command + V** to paste it. Escape dismisses the menu.

To change the shortcut, click the button next to **Clipboard History** and press a letter, digit, symbol, or Space with Control, Option, or Command. You can combine modifiers and add Shift. Press Escape to cancel. If the shortcut is unavailable, choose another combination. Click **Reset** to restore **Control + Option + V**.

### What gets saved

The app keeps **up to 25 distinct text and image entries** in memory, newest first. Copying or selecting an entry moves it to the top. **Clear History**, disabling history, or quitting the app clears the list and leaves the system clipboard intact.

- Tracking starts when history is enabled and the app is running. The app checks every 0.4 seconds, so rapid copies can be missed.
- MacPocket prefers PNG or TIFF images over text when both are available. It keeps up to 128 MiB of image data, dropping the oldest images as needed and skipping images larger than that limit.
- Text is saved as plain text. The app skips whitespace-only entries and text larger than 1,000,000 UTF-8 bytes.
- The app skips common clipboard markers for concealed, transient, and automatically generated content. **Unmarked passwords and sensitive screenshots can still appear in history.**

## Updates

1. Click the MacPocket icon in the macOS menu bar.
2. Choose **Check for Updates…**.
3. If an update is available, click **Install Update** and follow the prompts to relaunch MacPocket.

**Save any clipboard items you want to keep before updating.** Quitting or relaunching MacPocket clears clipboard history.

If the menu shows **View Releases on GitHub…**, quit MacPocket and [install the latest release](#get-started), replacing the copy in Applications.

## Build from source

1. [Download the source ZIP](https://github.com/Jeremytran188/MacPocket/archive/refs/heads/main.zip) and unzip it.
2. If you don’t have [Apple’s Command Line Tools](https://developer.apple.com/documentation/xcode/installing-the-command-line-tools), run `xcode-select --install` in Terminal and wait for installation to finish.
3. In Terminal, run these commands if you unzipped the project in Downloads. If you used another folder, adjust the path first.

   ```bash
   cd ~/Downloads/MacPocket-main
   /bin/bash Launch.command
   ```

The script downloads Sparkle, builds the app, and opens it. To install it, quit the app and move **MacPocket.app** from the `build` folder to Applications.

### Build without launching

Run `/bin/bash build.sh` from the project folder. The script verifies the Sparkle checksum, builds the app, applies an ad hoc signature, and verifies `build/MacPocket.app`.

### Test screen recognition

On a Mac, run these commands from the project folder to check text, a QR code with a caption, a blank image, and screenshot handling. The test generates images locally and uses a private pasteboard.

```bash
mkdir -p build
xcrun swiftc -parse-as-library -swift-version 5 Sources/ScreenRecognition.swift Sources/ScreenshotMonitor.swift Tests/ScreenRecognitionTests.swift -o build/test-recognition
build/test-recognition
```

## Publishing from Windows with GitHub Actions

Run these commands in PowerShell from the repository root on main. Use Node.js 22 or later. For a new signing identity, run once:

~~~powershell
node scripts/sparkle-key.mjs
~~~

Back up the private file in your user profile securely. Anyone with it can sign updates. Never commit or share it. If you already have a signing key, reuse it and its matching public key. The workflow accepts a Base64-encoded 32-byte Ed25519 seed.

1. Open [Actions secrets](https://github.com/Jeremytran188/MacPocket/settings/secrets/actions) and choose **New repository secret**. Name it **SPARKLE_PRIVATE_KEY**.
2. Copy the private value with the command below, paste it into the secret field, and save. Clear the clipboard and any clipboard history afterwards.

~~~powershell
Get-Content -Raw "$HOME/.macpocket-sparkle-key" | Set-Clipboard
~~~

3. Publish the workflow and public key.

~~~powershell
git add build.sh scripts/package-dmg.sh .github/workflows/release.yml scripts/sparkle-key.mjs SparklePublicKey.txt README.md
git commit -m "Automate signed MacPocket releases"
git push origin main
~~~

4. To publish an existing tag that has no release, open [Release MacPocket](https://github.com/Jeremytran188/MacPocket/actions/workflows/release.yml), choose **Run workflow** on **main** and enter the tag. Only release trusted tags. Each release becomes latest.
5. [Install the DMG](#get-started) on a Mac. Users with older builds lacking the key must do this once. Select **Check for Updates...** on a Mac. Verify installation and relaunch when the next version ships.

For subsequent releases, commit and push your changes first. Tag the intended commit and push the new tag:

~~~powershell
git tag v1.2.2
git push origin v1.2.2
~~~

Use increasing vMAJOR.MINOR.PATCH tags with major 1 to 9999 and minor and patch 0 to 99. CI sets the packaged version and computes the build as major times 10000 + minor times 100 + patch (10200 for v1.2.0). The source Info.plist stays unchanged. Keep build numbers increasing if switching to manual releases. Sparkle signs the update archive. The app remains ad-hoc signed and Gatekeeper may block it on other Macs.

## Publishing updates from a Mac

1. For each release after 1.1.0, increase both CFBundleVersion (integer build number) and CFBundleShortVersionString in Info.plist.
2. Run `/bin/bash build.sh --release` on the publishing Mac. The first run creates or reuses a Sparkle signing key in the login Keychain. Commit only the generated **SparklePublicKey.txt** with the source. Back up the private key securely and use the same key for future releases. See [Sparkle's signing instructions](https://sparkle-project.org/documentation/).
3. Test the built app on a Mac. The script signs the update archive using Sparkle. The app itself is ad-hoc signed and may be blocked by Gatekeeper on other Macs. Test the downloaded DMG and first launch on another Mac.
4. Create a GitHub release with the exact tag printed by the script (initially `v1.1.0`). Attach `MacPocket.dmg`, the versioned ZIP and `appcast.xml` from the printed directory, keeping their filenames. Mark the release as latest. Every latest release must include all three files.
5. Check that **Check for Updates…** reports the current version. On the next release, test installation and relaunch from the previous build.
