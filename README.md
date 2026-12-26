# Browser Toggle

A menu bar app for macOS 13 or later. The icon shows the browser macOS uses for HTTP links. Safari and Chrome use monochrome icons that adapt to the menu bar. Other browsers retain their app icons.

- **Click** to switch from Safari to Google Chrome or from any other browser to Safari. macOS may ask you to confirm. Keep your current browser to cancel.
- **Right-click or Control-click** for **About Browser Toggle**, **Set Safari**, **Set Chrome**, **Launch at Login**, and **Quit**. Missing browsers are disabled.
- **About Browser Toggle** shows the version and links to the [GitHub repository](https://github.com/blwinters/browser-toggle) and the folder containing the running app. Debug builds also link to the Xcode project if it still exists at its build location.
- **Launch at Login** is optional. A dash means macOS needs approval in System Settings. Click the item to open Login Items.

Browser Toggle asks macOS to change HTTP, then checks both HTTP and HTTPS. A checkmark means both agree. If macOS reports success but the requested HTTP browser hasn’t appeared after five retries, the app warns that it couldn’t verify the switch. A separate warning indicates that only HTTP matches. Check **System Settings → Desktop & Dock → Default web browser** if either warning appears. Changes made elsewhere appear within a few seconds.

There is no main window or Dock icon. The app uses AppKit and Service Management. It makes no network requests and requires no Accessibility permission, administrator access, or third-party libraries.

## Build and test

Open `BrowserToggle.xcodeproj` in Xcode 16 or later. Choose **Browser Toggle** and **My Mac**, then press **⌘R** to run or **⌘U** to test. Tests require macOS 14 or later. They use a simulated browser workspace and login callbacks, so running them leaves your default browser and Login Items unchanged.

To run the tests from the repository root, use

```sh
xcodebuild -project BrowserToggle.xcodeproj -scheme "Browser Toggle" \
  -configuration Debug -destination 'platform=macOS' -derivedDataPath .build/DerivedData test
```

Repeat with `-configuration Release` to check the public About panel links.

To build a locally signed Release copy from the repository root, run

```sh
xcodebuild -project BrowserToggle.xcodeproj -scheme "Browser Toggle" \
  -configuration Release -destination 'platform=macOS' -derivedDataPath .build/DerivedData build
```

## Install

Quit any development copy. In Finder, use **Go → Go to Folder** to open the project's `.build/DerivedData/Build/Products/Release` folder. Copy **Browser Toggle.app** into `~/Applications` and open it there. Enable **Launch at Login** from the installed copy if desired.

## Remove

Turn off **Launch at Login** if enabled, choose **Quit**, then move **Browser Toggle.app** to the Trash. Removing the app leaves your current browser preference in place.

## License

[MIT](LICENSE)
