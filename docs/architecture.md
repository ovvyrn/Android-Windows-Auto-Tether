# System Architecture

## Why Native Instant Hotspot Doesn't Work Everywhere

Apple’s **Instant Hotspot** uses Bluetooth Low Energy (BLE) advertisements and shared iCloud keys so macOS can remotely instruct an iPhone to spin up its Wi-Fi SoftAP.

On Windows 11, Microsoft’s **Phone Link** app implements a similar **Instant Hotspot** feature, **but** it requires manufacturer-level hooks inside **Link to Windows** (currently limited to Samsung One UI, OPPO/OnePlus/Realme ColorOS, vivo Funtouch OS, and HONOR MagicOS). On near-stock Android devices like Nothing OS, that button does not exist.

Additionally, starting around Android 14–17, Google restricted non-system apps from calling `TetheringManager` / SoftAP APIs directly without either root access or an ADB-privileged binder bridge.

---

## Solution Pipeline

```mermaid
flowchart LR
    PC["Windows 11 PC<br/>(Phone Link Calls / BT Connect)"] -->|"1. Classic Bluetooth<br/>Handshake"| BT["Android Bluetooth Stack"]
    BT -->|"2. Device Connected Event"| MD["MacroDroid<br/>(BluetoothTrigger)"]
    MD -->|"3. SetHotspotAction<br/>(API_V23 Binder)"| SH["Shizuku Server<br/>(uid=2000 shell)"]
    SH -->|"4. TetheringManager<br/>Privileged Call"| AP["Android Wi-Fi Hotspot<br/>(Mobile Data)"]
    AP -->|"5. Auto-Connect SSID"| PC
    PC -.->|"6. PC Shuts Down /<br/>Disconnects"| TO["Android Hotspot<br/>Auto-Timeout -> OFF"]
```

### Component Breakdown

1. **Trigger Layer (Bluetooth):**
   - Bluetooth acts purely as a low-power wake-up signal—not as the data pipe.
   - *(Why not Bluetooth PAN tethering? Bluetooth PAN typically caps out around 1–3 Mbps, whereas triggering the 5 GHz Wi-Fi hotspot gives full mobile data throughput.)*
2. **Automation Layer (`MacroDroid`):**
   - Listens passively for `BluetoothTrigger` (`m_btState: 2` / Device Connected) matching your PC’s paired Bluetooth device.
   - Fires `SetHotspotAction` (`state: 0` / Enable, `useLegacyMechanism: false` / Use Shizuku).
3. **Privilege Bridge (`Shizuku`):**
   - Runs `shizuku_server` as `shell` (`uid=2000`) started via ADB.
   - Allows MacroDroid to perform privileged tethering calls without unlocking the bootloader or rooting the phone.
   - On Android 17, stock `RikkaApps/Shizuku v13.6.0` (`targetSdk=36`) fails to pass the binder via `BinderSender` to client UIDs; **`thedjchi/Shizuku v13.7.0+`** patches Android 17 support.
4. **Teardown Layer (Native Android):**
   - Instead of relying on fragile exit macros when Bluetooth drops, Android’s built-in **Turn off hotspot automatically** feature monitors connected Wi-Fi clients and powers down the SoftAP when your laptop goes to sleep or shuts down.
