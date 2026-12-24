# Android-Windows Auto Tether

[![CI](https://github.com/ovvyrn/Android-Windows-Auto-Tether/actions/workflows/ci.yml/badge.svg)](https://github.com/ovvyrn/Android-Windows-Auto-Tether/actions/workflows/ci.yml)

A **rootless** automation workflow and Windows recovery toolkit that gives Windows 11 + unsupported Android phones (such as Nothing OS on Android 17) a **Mac-style Instant Hotspot** experience—without touching your phone to toggle Mobile Hotspot on.

---

## Why This Exists

On macOS + iPhone, Apple’s **Instant Hotspot** automatically wakes up your phone’s hotspot over Bluetooth when your laptop needs internet.

On **Windows 11**, Microsoft’s built-in **Phone Link Instant Hotspot** feature is restricted to select OEM skins (Samsung, OPPO/OnePlus/Realme, vivo, HONOR). Phones running near-stock Android—like the **Nothing Phone (4a) Pro**—are left out, and Android 15–17 blocks standard automation apps from toggling Wi-Fi Hotspot without elevated permissions or root.

**Android-Windows Auto Tether** solves this by combining Bluetooth connection detection, **MacroDroid**, and **Shizuku** (no root required), along with 1-click Windows ADB helper scripts and fixes for Android 17 and restricted Wi-Fi networks.

---

## Demo

![Bluetooth-triggered auto hotspot demo](docs/bluetooth-auto-hotspot-demo.gif)

---

## How It Works

```text
[Windows 11 Laptop] ──(Bluetooth Connect)──▶ [Android / MacroDroid Trigger]
         ▲                                              │
         │                                     (Shizuku uid=2000)
         │                                              ▼
  (Auto-Connect Wi-Fi) ◀──(Full-Speed Wi-Fi)── [Android Hotspot Enabled]
                                                        │
                        [Laptop Sleeps / Shuts Down] ───▼
                                          [Android Auto-Timeout Disables Hotspot]
```

1. Your Windows 11 PC connects to your phone over Bluetooth (either manually or automatically via **Phone Link Calls**).
2. **MacroDroid** catches the `Device Connected` Bluetooth event and invokes `Enable HotSpot` via **Shizuku**.
3. Your phone activates its Wi-Fi Hotspot on your own mobile data, and Windows 11 connects to the saved Wi-Fi SSID automatically.
4. When your laptop shuts down or disconnects, Android’s native **Turn off hotspot automatically** setting turns the hotspot off to save battery.

---

## Verified Test Environment

> Tested directly on:
> - **Phone:** Nothing Phone (4a) Pro running Nothing OS (Android 17)
> - **PC:** ASUS Windows 11 laptop (Build `26300`, Realtek Wi-Fi 6 / Bluetooth adapter)
>
> *Other Android 15/16/17 devices and Windows 10/11 PCs may work similarly, but have not been directly tested in this repository.*

---

## Visual Walkthrough

| MacroDroid Automation | Trigger Setup | Action Setup |
| :---: | :---: | :---: |
| ![MacroDroid Automation](assets/01-macrodroid-automation.png) | ![Bluetooth Trigger](assets/001-macrodroid-trigger.png) | ![Hotspot Action](assets/002-macrodroid-action.png) |

| Shizuku Running (`adb` mode) | Windows Bluetooth Paired | Windows Wi-Fi Connected |
| :---: | :---: | :---: |
| ![Shizuku Running](assets/02-shizuku-service.png) | ![Windows Bluetooth](assets/03-windows-bluetooth.png) | ![Windows Wi-Fi Connected](assets/04-windows-wifi-connected.png) |

*(Note: `thedjchi/Shizuku` `v13.7.0` displays `Version 13.6, adb` inside its status card.)*

---

## Tools at a Glance

| Windows Script | What it does | When to run it |
| :--- | :--- | :--- |
| [`scripts/Setup-MacroDroid-Perms.bat`](scripts/Setup-MacroDroid-Perms.bat) | Grants MacroDroid/Shizuku permissions, battery whitelists, disables ADB auth timeout; validates each step | First-time setup (USB) |
| [`scripts/Restart-Shizuku.bat`](scripts/Restart-Shizuku.bat) | Starts Shizuku over USB ADB by resolving `libshizuku.so` from `pm path` (with `start.sh` fallback) | After every phone reboot or banking-app toggle |
| [`scripts/Restart-Shizuku-Wireless.bat`](scripts/Restart-Shizuku-Wireless.bat) | Same as above, but over **Wireless ADB** (pair/connect prompts) | Cable-free recovery on a trusted private Wi-Fi/hotspot |
| [`scripts/Diagnose.bat`](scripts/Diagnose.bat) | Prints a redacted health report (Windows/ADB/device/Shizuku/MacroDroid/permissions/battery) and copies it to clipboard | Before opening a GitHub issue or when stuck |
| [`scripts/Trigger-Hotspot-BT.bat`](scripts/Trigger-Hotspot-BT.bat) | Fires a Bluetooth handshake to your phone from Windows (optional Phone Link alternative; `-Watch` mode watches for offline state) | You don't use Phone Link Calls |

All scripts auto-detect `adb.exe` (PATH, WinGet, Android SDK, `C:\platform-tools`), handle multiple connected devices with an interactive picker (or `-Serial <id>`), and clean up `adb shell` output quirks (CRLF, split APKs).

---

## Quick Start

1. **Install prerequisites on Windows & Android:**
   - PC: Install Google's official Android Platform-Tools:
     ```powershell
     winget install --id Google.PlatformTools -e
     ```
   - Phone: Install **MacroDroid** (Google Play Store) and the Android 17-compatible **Shizuku** fork from [`thedjchi/Shizuku` Releases](https://github.com/thedjchi/Shizuku/releases) *(required if you are on Android 17; see [Troubleshooting](docs/troubleshooting.md))*.
2. **Enable Developer options & USB debugging** on your phone (set **Default USB configuration → No data transfer**).
3. **Run first-time permission setup** (plug phone via USB):
   - Double-click [`scripts/Setup-MacroDroid-Perms.bat`](scripts/Setup-MacroDroid-Perms.bat) *(or follow the [manual ADB commands](docs/setup.md#option-b-manual-adb-setup-no-scripts))*.
4. **Start Shizuku:**
   - Double-click [`scripts/Restart-Shizuku.bat`](scripts/Restart-Shizuku.bat) *(or [`scripts/Restart-Shizuku-Wireless.bat`](scripts/Restart-Shizuku-Wireless.bat) on trusted Wi-Fi)*.
5. **Authorize & Configure MacroDroid:**
   - Open **Shizuku → Authorized applications** and enable **MacroDroid**.
   - Import [`macrodroid/Auto-Hotspot-Bluetooth.macro`](macrodroid/Auto-Hotspot-Bluetooth.macro) and point the trigger to your paired Windows PC *(or create it manually in 3 taps—see [`docs/setup.md`](docs/setup.md))*.
   - Optional: add a **Wi-Fi not connected** constraint so the hotspot only turns on when your phone isn't already on home/office Wi-Fi (see [Smart Hotspot Constraint](docs/setup.md#optional-smart-hotspot-constraint-save-battery--data)).
   - Enable **Turn off hotspot automatically** in Android Wi-Fi Hotspot settings, and check **Connect automatically** for that Wi-Fi network on Windows 11.

Full step-by-step instructions (including manual commands): **[`docs/setup.md`](docs/setup.md)**

---

## Documentation

- [`docs/setup.md`](docs/setup.md) — Step-by-step setup (scripted + manual ADB commands, wireless recovery, smart constraint, Windows BT trigger)
- [`docs/architecture.md`](docs/architecture.md) — System architecture & why Bluetooth + Shizuku + Wi-Fi works
- [`docs/troubleshooting.md`](docs/troubleshooting.md) — Real fixes for PG/public Wi-Fi SSL errors, Android 17 Shizuku bugs, banking apps, and Windows Bluetooth auto-disconnects

---

## Repository Structure

```text
Android-Windows-Auto-Tether/
├── README.md
├── LICENSE
├── .gitignore
├── scripts/
│   ├── Restart-Shizuku.bat             # 1-click USB ADB recovery launcher
│   ├── Restart-Shizuku-Wireless.bat    # 1-click Wireless ADB recovery launcher
│   ├── Setup-MacroDroid-Perms.bat      # 1-click permission & battery whitelist launcher
│   ├── Diagnose.bat                    # 1-click redacted diagnostic report
│   ├── Trigger-Hotspot-BT.bat          # Optional Windows-side Bluetooth wake trigger
│   ├── *.ps1                           # PowerShell engines for the launchers above
│   └── lib/
│       └── adb-common.ps1              # Shared ADB discovery, parsing, ABI/path helpers
├── macrodroid/
│   └── Auto-Hotspot-Bluetooth.macro    # Sanitized MacroDroid export (placeholder PC target)
├── docs/
│   ├── bluetooth-auto-hotspot-demo.gif
│   ├── setup.md
│   ├── architecture.md
│   └── troubleshooting.md
├── assets/
│   ├── 01-macrodroid-automation.png
│   ├── 001-macrodroid-trigger.png
│   ├── 002-macrodroid-action.png
│   ├── 02-shizuku-service.png
│   ├── 03-windows-bluetooth.png
│   └── 04-windows-wifi-connected.png
├── tests/
│   ├── Test-AdbCommon.ps1              # Unit tests for ADB output/ABI/path parsing
│   └── Test-Repository.ps1             # Validates JSON, scripts, launchers, and doc links
└── .github/
    ├── workflows/ci.yml                # Runs tests + validation on Windows
    └── ISSUE_TEMPLATE/                 # Bug report (asks for Diagnose output) & feature request
```

---

## Credits, Attribution & Licenses

This project does **not** claim to have invented Shizuku, MacroDroid, ADB, or Bluetooth tethering. My original contribution is the integration workflow, Windows recovery/setup batch scripts, sanitized macro configuration, and Android 17 / Nothing OS troubleshooting documentation (built and debugged with AI-assisted troubleshooting).

| Component | Author / Maintainer | License / Terms | Link |
| :--- | :--- | :--- | :--- |
| **Shizuku** (core) | RikkaApps | Apache License 2.0 *(APK redistribution restricted per upstream README)* | [RikkaApps/Shizuku](https://github.com/RikkaApps/Shizuku) |
| **Shizuku (Android 17 fork)** | thedjchi | Apache License 2.0 | [thedjchi/Shizuku](https://github.com/thedjchi/Shizuku) |
| **MacroDroid** | ArloSoft | Proprietary (Free / Pro on Google Play) | [MacroDroid](https://www.macrodroid.com/) |
| **Android SDK Platform-Tools (`adb`)** | Google | Android SDK License | [Android Developer Tools](https://developer.android.com/tools/releases/platform-tools) |
| **Scripts, Docs & Config in this repo** | ovvyrn | MIT License | [`LICENSE`](LICENSE) |
