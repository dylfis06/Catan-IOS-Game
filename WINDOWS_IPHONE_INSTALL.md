# Install Hexfrontier from Windows

The user reports successful installation and all 12 Phase 1 tests on a physical iPhone for the previous build. The subsequent trading/layout revision still needs a new successful GitHub Actions build and device validation. Local packaging tests alone do not establish that Xcode builds the app or that an iPhone runs it.

## Build and download

From PowerShell, push the committed changes:

```powershell
Set-Location 'C:\Users\Dylan\Documents\ChatGPT\Catan IOS Game'
git push origin master
```

1. Open your repository on GitHub, then **Actions → Unsigned iPhone IPA**. Relevant pushes to `master` or `main` start it automatically. To build again, choose **Run workflow**, select your branch, and confirm.
2. Wait for the entire job to succeed. On failure, inspect the failing step and download **Hexfrontier-Device-Build-Logs**. Build and packaging errors fail the job.
3. Open the successful run and download the artifact **Hexfrontier-Unsigned-IPA** (sign into GitHub if necessary).
4. Extract the downloaded artifact ZIP. Inside are `Hexfrontier-Unsigned.ipa` and its SHA-256 checksum. Give Sideloadly the `.ipa`, not the outer artifact ZIP. Do not unpack or modify the IPA itself.

Optionally compare the checksum with the accompanying `.sha256` text:

```powershell
Get-FileHash .\Hexfrontier-Unsigned.ipa -Algorithm SHA256
```

The workflow uses the selected Xcode on `macos-15`, Release configuration, `iphoneos`, and arm64 with signing disabled. Its separate `DerivedData/UnsignedDevice` directory avoids simulator products. Packaging validates the device platform in both Info.plist and Mach-O load commands, the configured bundle ID, unsigned status, executable permissions, and `Payload/Hexfrontier.app` archive structure. No Apple credentials or manually supplied certificates are needed in GitHub.

The existing simulator/core/simulation workflow remains intact. Standard GitHub-hosted runners are free for public repositories; private repositories must stay within their included Actions/storage allowance to avoid charges. Artifacts are retained for seven days. See [GitHub Actions billing](https://docs.github.com/en/billing/concepts/product-billing/github-actions).

## Sign and install on your iPhone

You need an iPhone running **iOS 17 or later**, a USB cable, Windows, and your free Apple Account. Download Windows Sideloadly from the [official site](https://sideloadly.io/), which supports free accounts. Follow its Windows prerequisite links for the web versions of iTunes and iCloud rather than Microsoft Store versions.

1. Connect and unlock your iPhone. Accept **Trust This Computer** and confirm that iTunes detects it.
2. Open Sideloadly, select your iPhone, and drag in `Hexfrontier-Unsigned.ipa`.
3. Use **Apple ID Sideload** mode. Enter your Apple Account locally, click **Start**, and complete authentication/2FA when prompted. Never put your account password in the repository or GitHub Actions secrets.
4. If prompted, trust your developer account in **Settings → General → VPN & Device Management**. Enable **Settings → Privacy & Security → Developer Mode**, following the restart/confirmation prompts, then launch Hexfrontier. See the [Sideloadly FAQ](https://sideloadly.io/faq.html).

The downloaded IPA cannot run unsigned. Sideloadly handles personal signing and provisioning using your free account; you do not need to buy membership or manually obtain signing certificates. Free personal provisioning expires after seven days, so refresh/reinstall regularly. Free accounts also have app/device limits. See [Apple's account overview](https://developer.apple.com/help/account/basics/about-your-developer-account/).

## Refresh, update, and preserve saves

Install updates over the existing app using the **same Apple Account and effective signed bundle identifier**. Do not uninstall first. Sideloadly's automatic refresh requires its daemon running on a PC with the phone reachable over USB or configured Wi-Fi. Modern iOS generally permits three free-account sideloaded apps. See the [Sideloadly FAQ](https://sideloadly.io/faq.html).

This repository fixes the app identity at `io.github.whotookdielon.hexfrontier` in `Config/AppIdentity.json`. The generator and checked-in project agree, and packaging rejects a different identifier. This is a one-time change from the former generic `com.hexfrontier.game`; it does not migrate data from an installation using that old identity.

Keep Sideloadly's bundle-ID settings consistent. If it adjusts the identifier for personal signing, record the final identifier and retain the same settings/account on future installs. If Apple rejects an unavailable identifier, choose a stable personal identifier before your first installation, update the configuration, regenerate with `python Scripts/generate_project.py`, commit, and rebuild. Changing identity later creates a different app container. Saves are local; there is no cloud-save migration.

If installation fails, retain Sideloadly's error log and check device detection, iOS version, Developer Mode, account authentication, provisioning expiry, and free-account limits. A successful CI build establishes compilation and packaging only; launch, gameplay, saving, and updating on your physical iPhone still need testing.
