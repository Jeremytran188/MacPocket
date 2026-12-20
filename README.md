# Turn Off Screen

Turn Off Screen is a menu bar app for Apple silicon MacBooks running macOS 13 or later. It switches off the built-in display and leaves the external desktop available while the MacBook lid is open.

## Updating the app

Users of 1.0.2 and earlier need one manual upgrade. Quit the app and replace the existing copy in Applications with the app from the [latest release](https://github.com/Jeremytran188/TurnOffScreenMac/releases/latest) once 1.1.0 is published. Launch the new copy.

Release builds offer **Check for Updates…** in the menu bar. On the second launch, Sparkle asks whether to check automatically. You can accept an update and relaunch from the update window. Relaunching clears clipboard history.

## Build on your MacBook

Unzip the project on your Mac. If you need Apple's Command Line Tools, run `xcode-select --install` in Terminal and finish the installation. [Apple's installation instructions](https://developer.apple.com/documentation/xcode/installing-the-command-line-tools)

In Terminal, from inside the project folder, run

```bash
/bin/bash Launch.command
```

You can also open the app from Finder or copy it to Applications. The build applies an ad-hoc signature for local use.

The first build downloads Sparkle and verifies the archive checksum. Local builds without the publisher's public key show **View Releases on GitHub…** instead of installing updates.

## Publishing updates from a Mac

1. For each release after 1.1.0, increase both CFBundleVersion (integer build number) and CFBundleShortVersionString in Info.plist.
2. Run `/bin/bash build.sh --release` on the publishing Mac. The first run creates or reuses a Sparkle signing key in the login Keychain. Commit only the generated **SparklePublicKey.txt** with the source. Back up the private key securely and use the same key for future releases. See [Sparkle's signing instructions](https://sparkle-project.org/documentation/).
3. Test the built app on a Mac. The script signs the update archive using Sparkle. The app itself is ad-hoc signed and may be blocked by Gatekeeper on other Macs. For public distribution, configure Developer ID signing and notarization before packaging.
4. Create a GitHub release with the exact tag printed by the script (initially `v1.1.0`). Attach both the versioned ZIP and `appcast.xml` from the printed directory, keeping their filenames. Mark the release as latest. Every latest release must include both files.
5. Check that **Check for Updates…** reports the current version. On the next release, test installation and relaunch from the previous build.

## Clipboard history

1. Enable **Keep clipboard history** in **Show Controls**. Enable **Open at Login** to start collecting text each time you sign in. Approve the login item in System Settings if prompted.
2. Copy some text. Press **Control + Option + V** anywhere or choose **Clipboard History** from the menu bar. To change the shortcut, click the shortcut button in controls and press your preferred combination. Choose a combination you don't already use in other apps.
3. Click an entry or use the arrow keys and Return. This puts the plain text back on the clipboard. Press **Command + V** to paste. Escape dismisses the menu.

History starts when the app is running and tracking is enabled. It keeps up to 25 distinct plain-text entries in memory, newest first. Copies made before launch, images, formatting, and text over 1 MB are excluded. Rapid copies between checks may be missed. The app skips common concealed and transient clipboard markers, but unmarked passwords or other sensitive text can appear.

**Clear History**, disabling history, or quitting removes the list. The current system clipboard stays intact.

## Use the app

1. Connect your monitor. In **System Settings → Displays**, use an extended desktop.
2. Select **Turn Off Built-in Display** in the control window or from the laptop icon in the menu bar.
3. Select **Turn On Built-in Display** to restore the panel manually. The app also requests restoration when the last extended monitor disconnects or when you quit.

If you close the control window, choose **Show Controls** from the menu bar icon or open the app again from Finder.

**Turn Off Automatically** is off initially. Enable it to switch off the built-in panel when an extended monitor is available. If you manually turn the built-in panel back on, the app waits for the next external monitor connection before switching it off again.

The display switch uses macOS's private SkyLight API, so behavior can vary by macOS version. Try the manual off/on and unplug steps on your Mac before enabling automatic mode. If the panel stays dark, reconnect the external monitor and select **Turn On Built-in Display**, or quit the app. Closing and reopening the lid or restarting macOS can also recover the screen. [SkyLight display switching on Apple silicon](https://github.com/calvincchan/displaytoggle)
