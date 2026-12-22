# MacPocket

MacPocket is a growing collection of everyday macOS utilities that share one place in your menu bar.

## Available tools

- **[Display controls](#display-controls)** let you work on an external monitor with your MacBook open and its built-in display off.
- **[Clipboard history](#clipboard-history)** lets you find and reuse copied text and images, including screenshots.

## Get started

MacPocket requires an **Apple silicon MacBook running macOS 13 or later**.

There’s no prebuilt app available yet. You can build and open MacPocket on your Mac in three steps.

1. [Download the source ZIP](https://github.com/Jeremytran188/MacPocket/archive/refs/heads/main.zip) and unzip it.
2. If you don’t have [Apple’s Command Line Tools](https://developer.apple.com/documentation/xcode/installing-the-command-line-tools), run `xcode-select --install` in Terminal and wait for installation to finish.
3. In Terminal, run these commands if you unzipped the project in Downloads. If you used another folder, adjust the path first.

   ```bash
   cd ~/Downloads/MacPocket-main
   /bin/bash Launch.command
   ```

The script downloads Sparkle, builds the app, and opens it. To install it, quit the app and move **MacPocket.app** from the `build` folder to Applications.

Open the app to see the controls. Closing the window leaves the app running in the menu bar. Choose **Show Controls** to reopen it. To start the app when you sign in, enable **Open at Login** and approve it in System Settings if prompted.

## Display controls

1. Connect your monitor. In **System Settings → Displays**, set it to extend the desktop. Both the built-in display and at least one external display must be active and outside any mirror group.
2. Choose **Turn Off Built-in Display** in the controls or the menu bar.
3. Choose **Turn On Built-in Display** to restore it. The app also tries to restore the panel when the last extended display disconnects or you quit.

**Turn Off Automatically** is off by default. Enable it to switch off the built-in display whenever an extended display is available, including at launch. If you turn the panel back on manually, it stays on for the rest of that connection. Disconnect all extended displays and reconnect one to trigger automatic switching again. Disabling automatic mode also restores a panel the app switched off.

### If the screen stays dark

Reconnect the external monitor and choose **Turn On Built-in Display** or **Quit MacPocket**. If necessary, close and reopen the lid or restart your Mac.

Display switching relies on the private macOS [SkyLight API](https://github.com/calvincchan/displaytoggle), so support can vary by macOS version. Test manual switching and unplugging the monitor before enabling automatic mode.

## Clipboard history

1. In **Show Controls**, enable **Keep clipboard history**. It's off by default.
2. Copy text or an image. For a screenshot, press **Command + Shift + Control + 3** for the full screen or **Command + Shift + Control + 4** and drag to select an area.
3. Press **Control + Option + V** anywhere or choose **Clipboard History** from the menu bar.
4. Select a text entry or image thumbnail with a click or the arrow keys and Return. This puts the full text or original image back on the clipboard. Press **Command + V** to paste it. Escape dismisses the menu.

To change the shortcut, click the button next to **Shortcut** and press a letter or digit with Control, Option, or Command. You can combine modifiers and add Shift. Press Escape to cancel. If the shortcut is unavailable, choose another combination.

### What gets saved

The app keeps **up to 25 distinct text and image entries** in memory, newest first. Copying or selecting an entry moves it to the top. **Clear History**, disabling history, or quitting the app clears the list and leaves the system clipboard intact.

- Tracking starts when history is enabled and the app is running. The app checks every 0.4 seconds, so rapid copies can be missed.
- MacPocket prefers PNG or TIFF images over text when both are available. It keeps up to 128 MiB of image data, dropping the oldest images as needed and skipping images larger than that limit.
- Text is saved as plain text. The app skips whitespace-only entries and text larger than 1,000,000 UTF-8 bytes.
- The app skips common clipboard markers for concealed, transient, and automatically generated content. **Unmarked passwords and sensitive screenshots can still appear in history.**

## Updates

To update a local build, quit the app, download a fresh copy of the source, and repeat the [setup steps](#get-started). Quitting clears clipboard history.

Builds with the publisher’s public key offer **Check for Updates…** through Sparkle. Other builds show **View Releases on GitHub…**. That page will be empty until the first release is published.

## Build without launching

Run `/bin/bash build.sh` from the project folder. The script verifies the Sparkle checksum, builds the app, applies an ad hoc signature, and verifies `build/MacPocket.app`.

## Publishing updates from a Mac

1. For each release after 1.1.0, increase both CFBundleVersion (integer build number) and CFBundleShortVersionString in Info.plist.
2. Run `/bin/bash build.sh --release` on the publishing Mac. The first run creates or reuses a Sparkle signing key in the login Keychain. Commit only the generated **SparklePublicKey.txt** with the source. Back up the private key securely and use the same key for future releases. See [Sparkle's signing instructions](https://sparkle-project.org/documentation/).
3. Test the built app on a Mac. The script signs the update archive using Sparkle. The app itself is ad-hoc signed and may be blocked by Gatekeeper on other Macs. For public distribution, configure Developer ID signing and notarization before packaging.
4. Create a GitHub release with the exact tag printed by the script (initially `v1.1.0`). Attach both the versioned ZIP and `appcast.xml` from the printed directory, keeping their filenames. Mark the release as latest. Every latest release must include both files.
5. Check that **Check for Updates…** reports the current version. On the next release, test installation and relaunch from the previous build.
