# Xia Music iOS Universal — Branding Inventory

## 1. Visual Identity & Color System (Set A — Aurora Prism)
Source: `brand/design-tokens.json` & `docs/brand-guidelines.md`

| Token | Value | Replaced BitChord Value |
|---|---|---|
| Primary / AccentColor (Dark & Universal) | `#38BDF8` (Sky Cyan) | `#FA2D57` (Apple Music Pink) |
| Primary / AccentColor (Light Mode) | `#0284C7` (Deep Sky Blue, WCAG AA contrast on `#F4F7FB`) | `#FA2D57` |
| Secondary Accent | `#2DD4BF` (Aurora Teal) | — |
| Ground Dark | `#070B12` | `#000000` / systemBackground |
| Ground AMOLED | `#000000` | — |
| Surface Dark | `#0F1724` | system secondary background |
| Surface Elevated | `#162235` | — |
| Ink on Dark / Muted | `#F0F7FF` / `#94A3B8` | — |
| Ground Light / Surface Light | `#F4F7FB` / `#FFFFFF` | — |

## 2. App Identity & Metadata
- **Display Name**: `Xia Music` (`CFBundleDisplayName`)
- **Project / Target Name**: `XiaMusic` (`XiaMusic-iOS-Universal`)
- **Bundle Identifier**: `app.xiamusic.XiaMusic`
- **Widget Extension Bundle ID**: `app.xiamusic.XiaMusic.widget`
- **App Group**: `group.app.xiamusic.XiaMusic`
- **URL Scheme**: `xiamusic://`
- **NSUserActivityType**: `app.xiamusic.playback`
- **Background Task IDs**: `app.xiamusic.download-sync`, `app.xiamusic.renewal`
- **Bonjour Services**: `_xiamusic._tcp`, `_googlecast._tcp`, `_smb._tcp`
- **Main Entry File**: `App/XiaMusicApp.swift` (`@main struct XiaMusicApp: App`)
- **Widget Entry File**: `Widget/XiaMusicWidget.swift`

## 3. Logo & Icon Assets (`Assets/Assets.xcassets`)
- **AppIcon** (`Default`): Generated from `brand/xia_icon_1024.jpg` across all required iOS/iPadOS icon sizes (`1024x1024`, `180x180`, `167x167`, `152x152`, `120x120`, `87x87`, `80x80`, `76x76`, `60x60`, `58x58`, `40x40`).
- **AppIconMonochrome** (`Mono`): Generated from `brand/xia_mono.svg` silhouette on `#070B12` ground.
- **AppIconMidnight** (`Midnight`): Generated from `brand/xia_mark.svg` Aurora Prism X-ribbon on `#070B12` deep obsidian ground.
- **AppIconGraphite** (`Graphite`): Generated from `brand/xia_mark.svg` on `#162235` slate-glass ground.
- **xia-logo / bch-logo**: Vector `brand/xia_mark.svg` & `brand/xia_mono.svg` used in Onboarding, About, Widget, and compact chrome.
- **LaunchScreen**: `Resources/LaunchScreen.storyboard` displaying Xia Music Aurora Prism emblem centered on `#070B12` dark ground (or `#F4F7FB` light ground).

## 4. Attribution & Open-Source Preservation
- `Resources/LICENSE` (GPL-3.0) and `Resources/THIRD_PARTY_NOTICES.md` preserved.
- `Resources/AudioLicenses/` (GPL-3.0, AGPL-3.0, Apache-2.0, MPL-2.0, LGPL-2.1, MIT, BSD-3-Clause) preserved verbatim.
- `Settings/LicenseAcknowledgementsView.swift` updated so all open-source notices (InnerTubeX, Orchard, Symphonia, Opus, libsoxr, EBU R128, LastWave, SMBClient, Phosphor/Material icons, BitChord upstream heritage) remain accessible in Settings → About → Acknowledgements.
