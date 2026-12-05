<img src="docs/icon.png" width="128" alt="Samsung Display Mate icon: a monitor with glowing level bars on a deep blue tile">

# Samsung Display Mate

Control the real brightness and volume of a Samsung smart monitor from your Mac, using your normal keyboard keys.

Samsung's Tizen monitors often don't respond to DDC, the standard way Mac apps control external displays. This menu bar app talks to the monitor over your local network instead. It starts working when the monitor is plugged in and steps aside when it's unplugged, so there's nothing to switch on and off.

Traffic stays on your local network. The app has no accounts, no cloud service and no analytics.

<img src="docs/settings-display.png" width="420" alt="The Display settings tab, with sliders for brightness, contrast, sharpness, color, tint and shadow detail, plus color tone and sound options">

## Features

- **Keyboard control:** brightness, volume and mute keys adjust the monitor directly. Keyboards that send F14 and F15 for brightness work too. Brightness moves in steps of about 1/16 like macOS. Volume accelerates like a knob: 1 per click when turning slowly, up to 8 when spinning fast. Hold Shift and Option for single steps. The volume feedback sound follows your setting in System Settings → Sound.
- **Native-looking level banner:** an animated glass capsule with the display's name, the percentage and 16 segments appears in the top corner, styled after the one in macOS 26 and later. Drag it for continuous adjustment.
- **Touch Bar:** the brightness control works, and a Control Strip button opens brightness and volume sliders for the monitor.
- **Automatic plug and unplug:** the app only takes over keys while the monitor is connected.
- **Sensible key routing:** volume keys apply only while the monitor's speakers are your sound output. Switch to headphones or USB speakers and the keys go straight back to macOS. Brightness keys apply when the pointer is on the monitor's screen.
- **Menu bar panel:** brightness and volume sliders, quick toggles and presets.
- **Presets:** Day, Night and Movie, each of which can be set from your current settings. Brightness is stored as a percentage, so presets carry over between monitors.
- **Schedule:** change preset at set times of day.
- **Brightness sync:** the monitor follows the brightness of the Mac's built-in display, whether it changes by keys, Touch Bar, Control Center or automatic brightness. An adjustable offset (−50 to +50 %) evens out panel differences, changes glide smoothly instead of jumping, and the monitor can switch to a warmer color tone while Night Shift is on.
- **Automation:** switch to the Mac's input when plugged in, and optionally power the monitor off and on with your Mac.
- **Advanced picture and sound settings:** contrast, sharpness, color, tint, shadow detail, color tone, sound mode, game mode and more.
- **Shortcuts and Control Center:** actions for brightness, volume, mute, game mode and presets.

## Requirements

- An Apple silicon Mac running macOS 27 or later
- A Samsung smart monitor or TV with IP Remote, on the same local network as your Mac
- **IP Remote** turned on, on the monitor

### Which monitors work

The app works with any Samsung monitor or TV that offers **IP Remote** (Samsung IP Control on port 1516). It doesn't assume a model:

- **Controls adapt.** When it connects, the app reads every setting it knows and hides any the monitor doesn't offer. Keys for a missing control go to macOS as usual.
- **Brightness scale adapts.** Most recent Samsung monitors use 0–50, some use 0–100 or 0–20. The app switches to 0–100 when the monitor reports a higher value. You can also set it by hand under **Display → Brightness Scale**.
- **Other ranges adapt.** A slider widens if the monitor reports a value outside the range seen on the test monitor.
- **Screen matching.** When pairing, the app links to a connected Samsung screen. If none reports Samsung's vendor ID, it uses any external screen instead.

Only the **Odyssey OLED G8 (G80SD, 2024)** has been tested, over DisplayPort. Community reports show the same protocol on the Smart Monitor M7 and the Odyssey OLED G9. If you try another model, please open an issue saying how it went and which controls appeared.

## Install

1. Download the zip from [Releases](https://github.com/EthanPany/samsung-display-mate/releases/latest), unzip it, and move the app to Applications.
2. Open the app. It isn't notarized, so macOS will block it the first time. Go to **System Settings → Privacy & Security** and choose **Open Anyway**.
3. On the monitor, turn on **IP Remote**: Settings → All Settings → Connection → Network → Expert Settings. Labels vary by firmware.
4. In the app's **Monitors** tab, click **Pair**, then select **Allow** on the monitor. Allow Local Network access if your Mac asks.
5. In the **General** tab, click **Allow…** to give it Accessibility access, which it needs to use your keyboard keys. You can also turn on **Open at login** here.

Accessibility access is only used to catch media keys. Sliders and presets work without it.

## Known limitations

- **Early release, one test monitor.** See the status table below.
- **The protocol is undocumented.** Samsung doesn't publish it for general use, so a firmware update could change or break it.
- **One pairing per monitor (reported).** Pairing another app the same way may sign this one out. Use **Pair Again** if that happens.
- **Other display utilities can conflict.** BetterDisplay, MonitorControl and similar apps may compete for the same keys, so quit them or turn off their key handling.
- **Updating resets Accessibility and asks for your keychain.** Releases aren't signed with a stable developer identity, so after an update you may need to remove the app from the Accessibility list and add it again, and enter your login password once when it asks to read its saved pairing (choose **Always Allow**). Building it yourself with your own Apple developer team avoids this.
- **Picture mode is read-only.** The test monitor refused picture mode changes in HDR, so the app only displays the current mode.
- **The macOS volume slider and Apple's Touch Bar volume control stay greyed out.** macOS sees no volume control on DisplayPort audio. Use your keys, the app's panel, or its Touch Bar button instead.
- **The level banner is drawn by this app.** The real macOS banner requires an entitlement that only Apple can grant (`com.apple.private.system-banner-client`), so the app draws a close match. It doesn't highlight the menu bar icon as the real one does, and an OS update may change how closely they match.
- **Brightness sync needs the built-in display and private macOS APIs.** It reads the Mac's brightness through DisplayServices and Night Shift through CoreBrightness. It's unavailable in clamshell mode and on desktop Macs. While it's on, brightness keys always change the Mac's display and the monitor follows. Contrast isn't synced, because macOS has no contrast setting to follow.
- **The Touch Bar button uses private macOS APIs.** If a future macOS removes them, the button won't appear, and the rest of the app is unaffected.

## What's been tested

| Feature | Status |
|---|---|
| Brightness and volume, by keys and sliders | Confirmed on the test monitor |
| Level banner | Confirmed |
| Touch Bar brightness control and Control Strip sliders | Confirmed |
| Automatic plug and unplug | Confirmed |
| Bonjour discovery and pairing | Confirmed |
| Other settings (contrast, color tone, game mode and so on) | The monitor accepts and reports the change, not all checked by eye |
| Control Center buttons | The app responds to the signal they send; not yet tried from Control Center itself |
| Shortcuts actions | Registered with macOS; not yet run from a shortcut |
| Schedule | Time logic is unit-tested; not yet watched through a real change |
| Brightness sync and Night Shift tone | Mapping is unit-tested and reading the Mac's brightness and Night Shift was checked on a MacBook; not yet watched on a monitor |
| Switching to another input | Only tested by re-selecting the current input |
| **Power off and on with the Mac** | **Untested on real hardware. Off by default. Keep your remote handy the first time you try it.** |

## How it works

The app uses Samsung IP Control, a JSON-RPC service over HTTPS on port 1516 of the monitor.

- **Detection:** display change callbacks spot the monitor by its vendor and model IDs, and Bonjour (`_samsungmsf._tcp`) finds its network address, even if that changes.
- **Sending:** commands go one at a time because the monitor resets overlapping connections, and only the newest slider value is sent.
- **Security:** the pairing token is kept in your Keychain, and the monitor's self-signed certificate is pinned at pairing. Anyone on your network who can answer the Allow prompt on the monitor could also pair, so use this on a network you trust, and don't expose the monitor's ports to the internet.

## Build from source

You'll need Xcode 27 and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
brew install xcodegen
xcodegen generate
open SamsungDisplayMate.xcodeproj
```

Choose your own team under Signing & Capabilities for each target before running.

```sh
# Unit tests
xcodebuild test -project SamsungDisplayMate.xcodeproj -scheme SamsungDisplayMate -destination 'platform=macOS'

# Checks against a real monitor, using a token from pairing
SDM_HOST=<monitor ip> SDM_TOKEN=<token> scripts/live-check.sh

# Release zip
scripts/build-release.sh 1.0.0
```

## Credits

Protocol details come from community work, especially [ha-samsungtv-smart](https://github.com/TheFab21/ha-samsungtv-smart) and its protocol reference, [ha-samsungtv-brightness](https://github.com/proandreyyy/ha-samsungtv-brightness), [samsung-ip-brightness](https://github.com/CottTheWizard/samsung-ip-brightness), and [this BetterDisplay thread](https://github.com/waydabber/BetterDisplay/issues/5861).

## License

[MIT](LICENSE). This project isn't affiliated with or endorsed by Samsung. Samsung and Odyssey are trademarks of Samsung Electronics.
