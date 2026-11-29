<a name="readme-top"></a>

<h1 align="center">TilesWM - Window Manager for macOS <br/>

<div align="center">
  <br>
  <a href="https://denissteinhorst.github.io/tiles-window-manager/">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="website/assets/TilesWmAppIcon_dark.png">
      <img src="website/assets/TilesWmAppIcon_light.png" alt="TilesWM Logo" height="128">
    </picture>
  </a>
  <br>
  <br>
  <p>- The Window Manager built around You. FancyZones-Inspired. For macOS. -</p>
  <p>
    <a href="https://denissteinhorst.github.io/tiles-window-manager/"><b>Website</b></a> ·
    <a href="https://denissteinhorst.github.io/tiles-window-manager/knowledge-base.html"><b>Knowledge Base</b></a> ·
    <a href="https://github.com/denissteinhorst/tiles-window-manager/releases/latest"><b>Download</b></a> ·
    <a href="https://github.com/denissteinhorst/tiles-window-manager/issues"><b>Issues</b></a>
  </p>
  <h1 align="center">&nbsp;</h1>
</div>

## About The Project

TilesWM lets you arrange windows into your personal tiles, switch layouts instantly and master multi-monitor workflows. If you love [FancyZones](https://learn.microsoft.com/en-us/windows/powertoys/fancyzones) on Windows, you'll feel right at home with TilesWM. It brings that same pixel-perfect precision and freedom to macOS. Refined, lightning-fast, and effortlessly intuitive. **Built for multitasking experts, seasoned power users, and anyone seeking unrestricted window control 🚀**

It was born from genuine frustration: 3 monitors at the office, an ultra-wide screen at home, only the MacBook for presentations. Every context change meant manually resizing and reorganizing windows, and the existing window managers just didn't match the level of control I'd grown used to on Windows. That's why I created TilesWM.

BUT: TilesWM is crafted exclusively for macOS. There are no plans for a Windows version. If you're on Windows, [FancyZones](https://learn.microsoft.com/en-us/windows/powertoys/fancyzones) (part of Microsoft PowerToys) is already there for you, and it's excellent.

TilesWM is now free and open source. [Read why](#why-not-in-the-app-store).

<p align="right">(<a href="#readme-top">back to top</a>)</p>

## Features

<details>
<summary>Click here to expand the Feature Overview</summary>
<br>

| Feature                         | Description                                                                                                |
| ------------------------------- | ---------------------------------------------------------------------------------------------------------- |
| Personal Setup Assistant        | A step-by-step onboarding flow that introduces the core features. Launch it anytime to revisit the basics. |
| Pixel-Perfect Profile Editor    | Design layouts with virtually no restrictions: any tile arrangement, size, overlap or exact aspect ratio.  |
| Precision Controls & Hotkeys    | Fine-tune activation mode, delays and shortcuts. Never interferes with macOS's native window management.   |
| Your Color, Your Profile        | Assign a unique accent color to each profile, making it instantly recognizable at a glance.                |
| Per-Profile Definitions         | Assign a unique activation key / method to each individual profile.                                        |
| One-Click Profile Creation      | "Auto-Map" the current arrangement of every open app into a reusable profile with a single tap.            |
| Always Active Mode              | Work without holding keys. Hold the deactivation key to pause snapping and place a window freely.          |
| Intelligent Multi-Monitor       | Detects connected displays and orientation, and automatically switches to the matching profile.            |
| Endless Profiles                | Store an unlimited number of profiles: one per project, location or workflow.                              |
| Fine-Grained Appearance         | Pick colors, opacity, tile density and visual intensity.                                                   |
| Runs from the Menu Bar          | A tiny status item instead of a Dock icon (optional autostart included).                                   |
| Profile Organization & Previews | Rename and reorder profiles, with live thumbnail previews of each layout.                                  |
| Export / Import                 | One-click backup and restore to move profiles and settings to another Mac. No iCloud required.             |
| Mouse Button Activation         | Trigger snapping via right, center or additional mouse buttons (4 & 5).                                    |
| Privacy by Default              | Runs entirely offline. No telemetry, no analytics, no data collection, no transmission.                    |
| Speaks the World's Language     | Adopts the macOS system language automatically (21 languages, see [Translations](#translations)).          |

...the complete, detailed list lives in [FEATURES.md](FEATURES.md). A comparison with Moom, BetterSnapTool, Divvy, Rectangle and Magnet can be found on the [Website](https://denissteinhorst.github.io/tiles-window-manager/#comparison).

</details>
<p align="right">(<a href="#readme-top">back to top</a>)</p>

## Prerequisites

TilesWM requires the following:

- macOS 15 (Sequoia) or later, fully supported on macOS 15 (Sequoia) and 26 (Tahoe)
- Apple Silicon Mac (Intel-based Macs are untested so far)
- Accessibility permission (requested during onboarding)

For building from source additionally:

- [Xcode](https://developer.apple.com/xcode/) with Swift 5.9+

  <p align="right">(<a href="#readme-top">back to top</a>)</p>

## Installation

> [!IMPORTANT]
> **macOS blocks the first launch, and that is expected.** TilesWM is free and not signed with a paid Apple Developer ID, so macOS stops the first launch once. The app is not damaged. To open it:
>
> 1. Unzip the download and drag `TilesWM.app` from the `TilesWM` folder into `Applications`.
> 2. Open TilesWM. When macOS says it can't verify the app, click **Done**. Do not click "Move to Trash".
> 3. Open **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to TilesWM. Confirm with your password or Touch ID.
>
> You only need to do this once. The full guide, including a Terminal alternative, is below.

<details>
<summary>Click here to expand the Installation Guide</summary>
<br>
<ul>
<li>
  <b>Option A) Download manually (recommended)</b>
  <br> <br>

1. Download the latest `tiles-window-manager-v<version>.zip` from the [Releases](https://github.com/denissteinhorst/tiles-window-manager/releases/latest) or the [Website](https://denissteinhorst.github.io/tiles-window-manager/)
2. Unzip it and drag `TilesWM.app` from the extracted `TilesWM` folder into your `Applications` folder
3. Open TilesWM. macOS will block the first launch because the app is not signed with an Apple Developer ID. This is expected for a free, open-source app. In the macOS message, click **Done**, not "Move to Trash". Then allow the app once:
   - Open **System Settings → Privacy & Security**, scroll down to the security message about TilesWM, and click **Open Anyway**. Confirm with your password or Touch ID.
   - Or run this in Terminal instead:

     ```bash
     xattr -dr com.apple.quarantine /Applications/TilesWM.app
     ```

4. Follow the onboarding to grant Accessibility permission

Only download from the [Releases](https://github.com/denissteinhorst/tiles-window-manager/releases) or the [Website](https://denissteinhorst.github.io/tiles-window-manager/).

Homebrew installation is planned and will be listed here once available.

</li>
  <br>
<li>
  <b>Option B) Build from source</b>

```bash
git clone https://github.com/denissteinhorst/tiles-window-manager.git
```

```bash
cd tiles-window-manager
open TilesWM.xcodeproj
```

Select the `tileswm` scheme and run it (⌘R). The project signs ad-hoc by default, so no Apple Developer account is needed. To sign with your own team instead, copy `Config/Local.xcconfig.example` to `Config/Local.xcconfig` and enter your team ID. This keeps the Accessibility permission stable across rebuilds.

</li>
</ul>
</details>
<p align="right">(<a href="#readme-top">back to top</a>)</p>

## Usage

<details>
<summary>Click here to expand the Usage Guide</summary>

<ul>
<br>
<li>
  <b>1) Create a profile</b>
  <br> <br>

Open the Profile Editor from the menu bar and drag to create tile zones, or create an "Auto-Mapped" profile that captures the tile layout from your current window positions with a single tap.

</li>
<br>
<li>
  <b>2) Snap your windows</b>
  <br> <br>

Hold your utility key (or the configured mouse button) while dragging a window and drop it into a tile. In Always Active Mode no key is required at all.

</li>
<br>
<li>
  <b>3) Switch between setups</b>
  <br> <br>

Cycle profiles via keyboard shortcut or the menu bar. When you connect or disconnect displays, TilesWM automatically switches to the matching profile.

</li>
<br>
</ul>

...every topic in detail (Onboarding, Context Menu, Settings, Profiles, Backup & Restore, Debug) is covered by more than 90 articles in the <a href="https://denissteinhorst.github.io/tiles-window-manager/knowledge-base.html">Knowledge Base</a>.

</details>
<p align="right">(<a href="#readme-top">back to top</a>)</p>

## Website

<details>
<summary>Click here to expand the Website Guide</summary>
<br>
<ul>
<li>
  <b>Where it lives</b>
  <br> <br>

The product page is plain static HTML / CSS / JS (no build step) inside [`website/`](website/) and is published via GitHub Pages at:
[https://denissteinhorst.github.io/tiles-window-manager/](https://denissteinhorst.github.io/tiles-window-manager/)

</li>
<br>
<li>
  <b>Local preview</b>

```bash
python3 -m http.server 5173 --directory website
```

</li>
<br>
<li>
  <b>Deployment</b>
  <br> <br>

| Trigger                              | Description                                        | Location                                                     |
| ------------------------------------ | -------------------------------------------------- | ------------------------------------------------------------ |
| Push to `main` touching `website/**` | Deploys the website automatically                  | [`.github/workflows/pages.yml`](.github/workflows/pages.yml) |
| Manual (`workflow_dispatch`)         | Deploys the website on demand from the Actions tab | [`.github/workflows/pages.yml`](.github/workflows/pages.yml) |

One-time setup: _Settings → Pages → Build and deployment → Source: GitHub Actions_.

</li>
</ul>
</details>
<p align="right">(<a href="#readme-top">back to top</a>)</p>

## Development Notes

<details>
<summary>Click here to expand the Development Notes</summary>
<br>

### Per-Monitor Coordinate System

TilesWM stores tiles in monitor-local coordinates (0,0 at each display's top-left; size in points). Runtime placement converts these local rects to global using the current display topology (NSScreen/CGDirectDisplayID). Legacy profiles created prior to this change are invalidated automatically and must be recreated.

More details: [docs/PerMonitorCoordinateSystem.md](docs/PerMonitorCoordinateSystem.md)

### Releasing

Versions follow semver, and the tag is always `v<MARKETING_VERSION>` (for example `v1.0.0`).

1. Bump `MARKETING_VERSION` (and `CURRENT_PROJECT_VERSION`) in the Xcode project.
2. Add the release notes as `docs/release-notes/v<version>.md`. The release workflow uses this file as the release text.
3. Commit, push, then tag and push the tag:

   ```bash
   git tag -a v1.0.0 -m "TilesWM 1.0.0"
   ```

   ```bash
   git push origin v1.0.0
   ```

4. [`.github/workflows/release.yml`](.github/workflows/release.yml) checks that the tag matches the app version, builds the app and publishes `tiles-window-manager-v<version>.zip` plus its `.sha256` checksum.
5. Update the version and SHA-256 checksum on the website to match the published file.

To build the same ZIP locally, run:

```bash
./scripts/build-release.sh
```

It builds a universal Release, seals it with an ad-hoc signature and writes the ZIP (app, `LICENSE`, `ADDITIONAL_TERMS` and `THIRD_PARTY_NOTICES`) and its checksum to `build/release/`. Every build produces a new checksum, so the website always lists the checksum of the published release file.

### Project Structure

```
tiles-window-manager/
├── TilesWM/              # Swift / SwiftUI sources (Controllers, Models, Services, Stores, Views, Locales)
├── TilesWM.xcodeproj/    # Xcode project
├── Assets/               # App icon & design sources
├── docs/                 # Technical documentation
├── scripts/              # Release build script
├── website/              # Product page (GitHub Pages)
└── FEATURES.md           # Complete feature list
```

</details>
<p align="right">(<a href="#readme-top">back to top</a>)</p>

## Troubleshooting

<details>
<summary>Click here to expand the Troubleshooting Guide</summary>
<br>
<ul>

### Snapping stopped working after updating macOS

macOS updates can sometimes reset accessibility permissions. Quit TilesWM, go to **System Settings → Privacy & Security → Accessibility**, remove TilesWM from the list, then relaunch the app. It'll ask for permission again, and you're back in business.

### Some apps won't snap properly

A few apps (like the macOS Settings or certain creative tools) set their own minimum window sizes, so they might not fit perfectly into smaller tiles, especially on compact displays. It's just how those apps are built, not a limitation of TilesWM.

### I can't drag windows between Spaces

TilesWM manages windows on your active Space. Moving windows between Spaces is a macOS thing. Switch to a different Space, and TilesWM is ready to help you there too.

### TilesWM won't launch

This is rare. Simply delete the app from your `Applications` folder and install it again. Your settings will be preserved.

</ul>
</details>
<p align="right">(<a href="#readme-top">back to top</a>)</p>

## Why not in the App Store?

Apple's current guidelines require every new submission to be sandboxed. Unfortunately, a sandbox blocks access to the Accessibility (AX) APIs a window manager must use. Without them TilesWM can't move or resize other windows, nor listen for global hotkeys. Legacy apps like Magnet, Divvy and BetterSnapTool were approved before that rule existed.

> **Developer's Note:** A lot has happened over the past year, at work, in my personal life and everywhere in between. On Apple's side, however, nothing has changed: the "grandfathered" apps may still be listed and sold in the App Store. My app, on the other hand, still isn't approved because of the changed sandbox rules. As I said before, I thought that paying the same Apple Developer fee as everyone else would give me the same "rights" as everyone else. Apparently I was wrong. So I've decided to leave the Apple Developer Program, stop paying the $99 a year and stop fighting windmills. TilesWM is now open source under the GPL-3.0-or-later license, and this is how I give something back to the community. Enjoy the app, and I hope it makes your everyday work easier too!
>
> PS: Of course I'll keep developing TilesWM and fixing bugs. Just because it can't be "sold" doesn't mean I care any less about this project.
>
> Denis

The original discussion with Apple is still available in the [Apple Developer Forums](https://developer.apple.com/forums/thread/805780).

<p align="right">(<a href="#readme-top">back to top</a>)</p>

## Translations

TilesWM speaks 21 languages with the help of modern AI translation:

English, Simplified Chinese, Japanese, Spanish, German, French, Korean, Portuguese, Italian, Russian, Dutch, Turkish, Swedish, Polish, Danish, Norwegian, Finnish, Czech, Hungarian, Greek, Arabic

Spotted a phrase that misses the mark or a missing language? The language files live in [`TilesWM/Locales`](TilesWM/Locales). Just open a pull request with your improved translation.

<p align="right">(<a href="#readme-top">back to top</a>)</p>

## Contributing

Found a bug, have a feature idea, or need clarification? [Open an issue](https://github.com/denissteinhorst/tiles-window-manager/issues/new/choose) in this repository and pick the matching template. Each submission gets reviewed, and high-impact fixes ship first. Pull requests are welcome, too.

- [Report a Bug](https://github.com/denissteinhorst/tiles-window-manager/issues/new?template=bug_report.md)
- [Request a Feature](https://github.com/denissteinhorst/tiles-window-manager/issues/new?template=feature_request.md)
- [Ask a Question](https://github.com/denissteinhorst/tiles-window-manager/issues/new?template=ask-a-question.md)

  <p align="right">(<a href="#readme-top">back to top</a>)</p>

## License

TilesWM is free and open source software, built by the community, for the community. It is licensed under the [GNU General Public License v3.0 or later](LICENSE) (`GPL-3.0-or-later`) with [additional terms](ADDITIONAL_TERMS) under Section 7 of the GPL.

In short, you may use, study, modify and share TilesWM. If you distribute it or a modified version:

- The complete source code must be available under the same license, so TilesWM and every fork stay open source.
- Keep the attribution **"Based on TilesWM by Denis Steinhorst"** with a link to this repository in the About window or wherever your version shows its license information.
- Mark modified versions as different from the original.
- Use your own name, logo and app icon (see [Trademark](#trademark)), and your own bundle identifier instead of `dev.steinhorst.tileswm`.

Third-party components keep their own licenses, listed in [THIRD_PARTY_NOTICES](THIRD_PARTY_NOTICES).

<p align="right">(<a href="#readme-top">back to top</a>)</p>

## Trademark

The name "TilesWM", the TilesWM logo and the app icon identify the original project and are not covered by the open source license. Forks and modified versions must use a different name, logo and app icon. Saying that your project is "based on TilesWM" is welcome and required by the license. For any other use of the name or logo, please ask first.

<p align="right">(<a href="#readme-top">back to top</a>)</p>

## Contact

Denis Steinhorst - [steinhorst.dev](https://www.steinhorst.dev) · [GitHub](https://github.com/denissteinhorst) · [LinkedIn](https://linkedin.com/in/denissteinhorst) · [Xing](https://www.xing.com/profile/Denis_Steinhorst)

Project Link: [https://denissteinhorst.github.io/tiles-window-manager/](https://denissteinhorst.github.io/tiles-window-manager/)

<p align="right">(<a href="#readme-top">back to top</a>)</p>

## Closing words

TilesWM is a free, open source project without ads, telemetry or tracking. Your workflow is yours alone. If you love TilesWM, the best way to support it is to share it with your circle and grant a ⭐️ on [GitHub](https://github.com/denissteinhorst/tiles-window-manager).

  <p align="right">(<a href="#readme-top">back to top</a>)</p>

## Credits

- Inspired by [FancyZones](https://learn.microsoft.com/en-us/windows/powertoys/fancyzones), part of Microsoft PowerToys
- Best-README-Template [from: othneildrew](https://github.com/othneildrew/Best-README-Template)
- Fast, reliable and precise documenting [claude.ai](https://claude.ai)

FancyZones is a trademark of Microsoft Corporation. TilesWM is an independent product not affiliated with, endorsed by, or sponsored by Microsoft.

  <p align="right">(<a href="#readme-top">back to top</a>)</p>

## Stack Documentation

|               | Website                                                     | Description                                  | Documentation                                                                          |
| ------------- | ----------------------------------------------------------- | -------------------------------------------- | -------------------------------------------------------------------------------------- |
| Swift         | [Swift](https://www.swift.org)                              | Powerful and intuitive programming language  | [Swift Docs](https://www.swift.org/documentation/)                                     |
| SwiftUI       | [SwiftUI](https://developer.apple.com/xcode/swiftui/)       | Declarative UI framework for Apple platforms | [SwiftUI Docs](https://developer.apple.com/documentation/swiftui)                      |
| AppKit        | [AppKit](https://developer.apple.com/documentation/appkit)  | Native macOS application framework           | [AppKit Docs](https://developer.apple.com/documentation/appkit)                        |
| Accessibility | [Accessibility](https://developer.apple.com/accessibility/) | AX APIs used to move and resize windows      | [AX Docs](https://developer.apple.com/documentation/applicationservices/axuielement_h) |
| Xcode         | [Xcode](https://developer.apple.com/xcode/)                 | Apple's integrated development environment   | [Xcode Docs](https://developer.apple.com/documentation/xcode)                          |
| GitHub Pages  | [GitHub Pages](https://pages.github.com)                    | Static hosting for the product page          | [Pages Docs](https://docs.github.com/en/pages)                                         |
