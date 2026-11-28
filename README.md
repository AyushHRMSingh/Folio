<div align="center">

<img src="Resources/AppIcon-1024.png" alt="Folio app icon" width="160" height="160">

# Folio

**A quiet, fast manga & webtoon reader for the Mac.**

Your shelf, your sources, your Mac. No accounts, no ads, no telemetry.

<p>
  <img alt="macOS 15+" src="https://img.shields.io/badge/macOS-15%2B-1c1a17?style=flat-square&logo=apple&logoColor=C9A24A">
  <img alt="Swift 6" src="https://img.shields.io/badge/Swift-6-7A1F24?style=flat-square&logo=swift&logoColor=white">
  <img alt="SwiftUI + AppKit" src="https://img.shields.io/badge/SwiftUI%20%2B%20AppKit-native-1E4A3A?style=flat-square">
  <img alt="Privacy: local only" src="https://img.shields.io/badge/privacy-local%20only-8B5A2B?style=flat-square">
</p>

<a href="#-install">Install</a> · <a href="#-features">Features</a> · <a href="#-sources">Sources</a> · <a href="#-privacy">Privacy</a> · <a href="#-building-from-source">Build</a>

</div>

<br>

Folio is a simple Mac alternative to Tachimanga and Mihon. Read your own files, your OPDS server, or sources from
Tachiyomi/Mihon-compatible extensions you choose to add. **Webtoon reading comes first**: long strips scroll
smoothly from one chapter into the next, and pages never jump around while they load.

It is built to do a few things well: be **simple**, be **fast**, and stay **stable**.

<br>

## ✦ Features

<table>
<tr>
<td width="50%" valign="top">

### 📜 Reading
- **Webtoon mode** by default, plus paged left-to-right and right-to-left
- **Continuous scrolling** across chapters, forwards and backwards
- **No jumping while pages load**: what you're reading stays put
- Pinch, double-click or <kbd>+</kbd> <kbd>−</kbd> <kbd>0</kbd> to zoom, separate from page width
- Laptop-friendly margins, auto-scroll, tap zones
- Double-page spreads, split wide pages, crop borders
- **Per-comic settings** that override your defaults

</td>
<td width="50%" valign="top">

### 📚 Library
- Categories, filters, sort, and a random pick
- Grid, compact and list views with unread and downloaded badges
- **Continue reading** and recents
- **Global search** across every source at once
- Automatic library updates on a schedule you pick
- Migrate a series to another source; your progress comes along

</td>
</tr>
<tr>
<td width="50%" valign="top">

### ⬇️ Downloads
- Download queue for offline reading
- Download the next 1, 5 or 10 chapters, all unread, or everything
- Delete chapters automatically after you read them
- Storage tools: see and clear cache and downloads

</td>
<td width="50%" valign="top">

### 🔒 Privacy & safety
- **Incognito mode** and clear history
- **Touch ID or PIN lock**
- **Privacy blackout** that hides the window's contents
- Backup and restore, including **Tachiyomi / Mihon (`.tachibk`)**
  and **Tachimanga (`.tmb`)** imports

</td>
</tr>
</table>

<br>

## ✦ Sources

Folio comes with **no content**. You bring your own:

| Source | What it is |
| :-- | :-- |
| 🗂️ **Local files** | `.cbz`, `.zip`, or plain image folders on your Mac |
| 🌐 **OPDS servers** | Komga, Kavita, Calibre-Web and other OPDS catalogues |
| 🧩 **Extensions** | Tachiyomi/Mihon-compatible extensions from repos *you* add, run by the open-source [Suwayomi](https://github.com/Suwayomi/Suwayomi-Server) engine. Includes source filters, per-source settings, and a built-in web view for sites that need it |

<br>

## ✦ Install

> [!NOTE]
> There is no prebuilt download yet. Building takes a minute and needs no admin rights.

**You'll need**

- macOS 15 (Sequoia) or later
- Xcode or the Swift 6 command line tools
- **Java 21+**, *only* if you want extensions. [Eclipse Temurin 21](https://adoptium.net/temurin/releases/?os=mac&package=jdk&version=21) works well

**Then**

```bash
git clone https://github.com/AyushHRMSingh/Folio.git
```

```bash
cd Folio && ./install.sh
```

That builds **Folio.app** into `~/Applications`. Open it from there or from Spotlight. A short setup walks you through
the basics on first launch. Run `./install.sh` again any time to update.

<br>

## ✦ Privacy

Everything stays on your Mac:

```
~/Library/Application Support/Folio          your library, settings, downloads
~/Library/Application Support/FolioEngine    the extension engine (only if you use extensions)
```

There are **no accounts, no analytics and no telemetry**. Folio only goes online for the sources you add, plus a one-time
download of the extension engine, which is checked against a pinned SHA-256 checksum before it runs.

<br>

## ✦ Building from source

```bash
swift build -c release                      # build everything
```

```bash
.build/release/foliotest                    # core self-test (offline)
```

```bash
.build/release/foliotest --extensions       # also tests the real extension engine (needs network + Java)
```

<details>
<summary><b>Project layout</b></summary>

<br>

| Path | What's in it |
| :-- | :-- |
| `Sources/FolioCore` | The engine room, no UI: models, sources (local, OPDS, extensions), library, storage |
| `Sources/FolioApp` | The SwiftUI app and the native AppKit reader canvas |
| `Sources/foliotest` | End-to-end self-test of the core |
| `Tools/` | QA harness, test-data generator, icon builder |
| `Resources/` | App icon (`AppIcon.svg` is the source; rebuild with `Tools/make-icon.sh`) |

Architecture notes live in [`CLAUDE.md`](CLAUDE.md), the feature checklist in [`PARITY.md`](PARITY.md), and ideas in
[`FEATURES.md`](FEATURES.md).

</details>

<br>

## ✦ Disclaimer

Folio is a reader. It ships with **no content, no extension repos and no sources**. Extensions and repos are made by
third parties; you choose what to add, and **you alone are responsible for what you import, read or download with
Folio**, and for following the law where you live.

Folio does not condone reading copyrighted work without paying for it. When a series is officially available, read it
there and support the people who make it. 💛

<br>

## ✦ License

No license has been chosen yet; all rights are reserved by the author until one is added.
Third-party software and trademarks are covered in [`NOTICE.md`](NOTICE.md).

<br>

<div align="center">
<img src="Resources/AppIcon-1024.png" alt="" width="40">
<br>
<sub>Made for reading on the Mac.</sub>
<br>
<br>
<br>
<sub><i>Vibecoded With Disdain</i></sub>
</div>
