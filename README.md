# KrisKontroller

<img src="web/icon.png" width="80" height="80" alt="Metallic KK monogram with electric blue illumination">

An iPhone remote for Samsung and Vizio SmartCast televisions, built with Flutter and a native iOS bridge. Pair directly with a television on your home network or explore both manufacturers in the offline demo.

## Install on your iPhone

KrisKontroller supports iPhones running iOS 15 or later. Download the device IPA to the Files app on your iPhone. [Download KrisKontroller.ipa](https://github.com/cpinnick/UniRemote/releases/latest/download/KrisKontroller.ipa)

**Updating an existing installation?** Keep it installed and use the same Apple Account in AltStore Classic. In **My Apps → +**, select the new IPA to update in place and retain your saved televisions and settings. If your TV asks to approve the new name, choose **Allow**.

1. On Windows, install AltServer, iTunes and iCloud as described in the official Windows guide. Plug in your unlocked iPhone, trust the PC, and enable Wi-Fi sync in iTunes. [AltStore Classic setup](https://faq.altstore.io/altstore-classic/how-to-install-altstore-windows)
2. In the AltServer tray menu, choose **Install AltStore** and select the iPhone. Use your free Apple Account. On the iPhone, trust your profile in **Settings → General → VPN & Device Management**. On iOS 16 or later, enable **Settings → Privacy & Security → Developer Mode** and follow the restart prompt.
3. With AltServer running, open **AltStore Classic → My Apps → +** on your iPhone and select **KrisKontroller.ipa**. Open KrisKontroller, allow local network access, and select your TV or **Try offline demo**.
4. Before seven days pass, open **My Apps → Refresh All** with AltServer running and both devices on the same Wi-Fi, or connected via USB. The remote works with the PC off between refreshes. [AltStore refresh guide](https://faq.altstore.io/altstore-classic/your-altstore)

## Build and preview

Run **Actions → Build KrisKontroller for iPhone → Run workflow** in a public repository with this source. The workflow uses the standard macOS runner, packages the arm64 device app, validates the IPA, and launches the app on an iPhone simulator before publishing its release files. [GitHub Actions billing](https://docs.github.com/en/billing/concepts/product-billing/github-actions)

To preview the interface on Windows, build the web target using the commands below, double-click **Preview.cmd**, and choose **Try offline demo**. **Devices → Run demo discovery** simulates the TV approval prompt.

## Use a soundbar or home theater

Open **Audio** to control the selected soundbar. **Devices → Find devices** searches for local SmartCast audio menus. You can also enter a private IP address and review the soundbar certificate. Supported bars use pinned HTTPS on port 9000 or 7345 without a TV PIN. The app combines device-reported audio values and limits, checks setting writes by reading them back, and leaves inconsistent ranges read-only. Surround levels belong to the parent soundbar. The speaker illustration depicts the layout and control activity.

**Home Theater → Add room** links a saved TV and an optional Wi-Fi soundbar. For an ARC or eARC system already configured for system audio, choose **HDMI-CEC via TV**. KrisKontroller sends one TV volume command. The TV determines where it goes. **New scene** saves the inputs, power actions and audio profile you select. Tap a scene to run it and review each result.

| Example system | Integration scope |
| --- | --- |
| SmartCast SB36512-F6, SB46514-F6 and Elevate P514a-H6 | Direct controls depend on the audio menu and certificate returned by that individual unit. |
| V-Series V51-H6, M-Series M512a-H6 and All-in-One V21d-J8 | Use the TV volume route with compatible HDMI-CEC equipment. Family name, channel count and Bluetooth audio support alone do not establish Wi-Fi remote capability. |
| Elevate SE SL512X-0806 and other BLE advertisements | iPhone can discover Vizio advertisements, connect and inspect GATT services. The current iOS driver has no authenticated command profile. |
| Offline demo | Simulated 5.1.2 array, inputs, formats, profiles, rooms and scenes. No device traffic. |

Reference implementations and model guides: [pyvizio](https://github.com/raman325/pyvizio), [vizaio](https://github.com/raman325/vizaio), [SmartCast API](https://github.com/exiva/Vizio_SmartCast_API), [Home Assistant](https://www.home-assistant.io/integrations/vizio/), [Elevate manual](https://cdn.vizio.com/misc/KBImages/models/p514ah6/2021_P514a-H6_UM-ENG.pdf), [V21d guide](https://cdn.vizio.com/user-manual/PDF/2021/Audio/V21d-J8_UM-ENG-ada.pdf), [Elevate SE Bluetooth implementation](https://github.com/daniel5151/vizio-elevate-ctl).

## Use your television

- **Vizio SmartCast** uses local HTTPS on 7345 or 9000. Choose the discovered television or enter its address. Review the certificate, request a PIN, then enter the four digits shown on the television. Quick Start may be needed for power-on. You can change that setting on the television.
- **Vizio inputs and apps** come from the selected television. Open an app on the TV and refresh the launcher to add its verified shortcut for this connection. For text entry, focus a field on the TV and send printable ASCII from the phone.
- **Studio → App settings** offers five motion profiles and a replay of the startup sequence. **Devices → Run demo discovery** previews both pairing flows. The simulated Vizio PIN is 2468.

- Turn on the TV and put the iPhone on the same home network. Tap **Find a television**, allow **Local Network**, then select the TV. If discovery misses it, enter the private IPv4 address from the TV’s network settings.
- Use secure port **8002** first. Review the TV name, address and certificate, request pairing, then select **Allow** on the TV. KrisKontroller saves the certificate fingerprint and issued token in the iPhone Keychain. If the certificate changes, verify the television before forgetting and pairing its profile again.
- Older sets can use **8001** or the classic **55000** connection with on-screen approval on a trusted home network. PIN-encrypted 2014–2015 sets need a different provider. Discovery uses declared Bonjour services, direct device identification and saved addresses.
- Use the ring or touchpad for navigation. Hold a direction or rocker on supported WebSocket TVs. **More controls** contains playback, channel and TV menu keys. Samsung WebSocket key commands report dispatch. The TV determines their effect. Direct HDMI commands vary by model. **Inputs → Open TV source menu** lets you select an input on the TV.
- **Apps** enables launch after the TV lists a service or confirms its application ID. Other apps reported by the TV appear alongside the eleven built-in services. **Edit shortcuts** changes order and favorites. **Studio → Remote layout** assigns favorite keys and creates named key sequences.
- In **Devices**, edit the wake address to match the TV’s active network adapter. **Power → Wake television** sends a unicast Wake-on-LAN packet. Delivery depends on network standby and router support. **Devices → Connection diagnostics** shows the observed connection, firmware when available and keyboard readiness.
- **Voice** supports short English commands on iPhones with on-device recognition. A compatible TV text field must announce itself before **Keyboard** enables. The demo uses samples for both features.

## Develop and verify

The Windows helper resolves the current user profile, checks the C-drive project location and bootstraps Flutter **3.50.2** into `.tooling`. Run these commands from a PowerShell window in the project. The serial test configuration suits smaller computers.

```powershell
.\tool\flutter.ps1 pub get --enforce-lockfile
.\tool\flutter.ps1 analyze --no-pub lib test
.\tool\flutter.ps1 test --no-pub --concurrency=1
.\tool\flutter.ps1 build web --release --no-web-resources-cdn --no-tree-shake-icons
```

The provider contract lives in `lib/engine/types.dart`, the Samsung and SmartCast transports in `lib/engine/`, application state in `lib/app/`, and visuals in `lib/ui/`. The iOS bridge handles Keychain, Bonjour, network changes and on-device speech.

The SmartCast implementation follows the published wire protocol. Source and in-app notices credit the MIT-licensed mappings. [SmartCast API notes](https://github.com/exiva/Vizio_SmartCast_API) · [pyvizio](https://github.com/raman325/pyvizio) · [vizaio](https://github.com/raman325/vizaio) · [Home Assistant integration](https://www.home-assistant.io/integrations/vizio/)

## Credits

The Samsung transport is an independent Dart implementation informed by the LGPL-3.0 samsung-tv-ws-api protocol reference, the MIT samsungctl classic framing reference and Home Assistant’s compatibility notes. [samsung-tv-ws-api](https://github.com/xchwarze/samsung-tv-ws-api) · [samsungctl](https://github.com/Ape/samsungctl) · [Home Assistant](https://www.home-assistant.io/integrations/samsungtv/)

The mark, instrument painters, icon set and screen artwork are original. DM Sans and Barlow Condensed are bundled with their SIL Open Font Licenses under `assets/fonts`. Flutter and dependency notices are available in **Studio → App settings → Open-source licenses**. [Flutter license](licenses/Flutter-BSD.txt) · [DM Sans license](assets/fonts/DMSans-OFL.txt) · [Barlow Condensed license](assets/fonts/BarlowCondensed-OFL.txt)
