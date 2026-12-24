# Complete Setup Guide

Follow this guide to set up **Android-Windows Auto Tether** from scratch using either the 1-click `.bat` scripts or manual ADB commands.

---

## Prerequisites

### On Windows 11
1. Working **Bluetooth** and **Wi-Fi** adapters.
2. Install Google’s official **Android SDK Platform-Tools (`adb`)**:
   ```powershell
   winget install --id Google.PlatformTools -e
   ```
   *(Or download the official zip from [developer.android.com](https://developer.android.com/tools/releases/platform-tools).)*

### On Android
1. **MacroDroid** — install from the Google Play Store.
2. **Shizuku** —
   - On **Android 17** (and newer builds where official Shizuku `v13.6.0` shows an empty Authorized Apps list), install the **`thedjchi/Shizuku` (`v13.7.0+`)** APK directly from [thedjchi/Shizuku Releases](https://github.com/thedjchi/Shizuku/releases).
   - *(If you already installed the Play Store version of Shizuku and hit the empty-apps bug, uninstall it completely before installing the fork.)*

---

## Step 1: Prepare Android Developer Options

1. Open **Settings → About phone** and tap **Build number** 7 times to enable **Developer options**.
2. Open **Settings → System → Developer options** and configure:
   - **USB debugging:** `ON`
   - **Default USB configuration:** `No data transfer` *(prevents Android from killing Shizuku when you unplug the USB cable)*
   - **Disable adb authorization timeout:** `ON` *(keeps your PC trusted)*
3. Pair your phone and Windows 11 PC over **Bluetooth** (`Windows Settings → Bluetooth & devices → Add device`).

---

## Step 2: Grant Permissions & Start Shizuku

### Option A: Using the 1-Click Scripts (Recommended)
1. Plug your phone into your Windows PC via USB.
2. Unlock your phone and tap **Allow** on *"Allow USB debugging?"* (check **Always allow from this computer**).
3. Run [`scripts/Setup-MacroDroid-Perms.bat`](../scripts/Setup-MacroDroid-Perms.bat). It verifies MacroDroid/Shizuku are installed, prints `[OK]`/`[FAIL]` per permission step, and exits non-zero if anything critical fails.
4. Run [`scripts/Restart-Shizuku.bat`](../scripts/Restart-Shizuku.bat) (USB) — or [`scripts/Restart-Shizuku-Wireless.bat`](../scripts/Restart-Shizuku-Wireless.bat) if you prefer Wireless ADB on a trusted private Wi-Fi/hotspot.
5. Wait for `[OK] Shizuku is running!`, then unplug your USB cable.

> If multiple Android devices are connected (emulator, second phone), the scripts show a picker menu. For automation, pass `-Serial <device-id>` as an argument.

### Option B: Manual ADB Setup (No Scripts)
Plug your phone in via USB, open PowerShell, and run:

```powershell
# 1. Confirm your phone shows as "device" (not "unauthorized")
adb devices

# 2. Grant MacroDroid & Shizuku permissions needed on Android 15-17
adb shell pm grant com.arlosoft.macrodroid android.permission.WRITE_SECURE_SETTINGS
adb shell pm grant com.arlosoft.macrodroid android.permission.NEARBY_WIFI_DEVICES
adb shell pm grant com.arlosoft.macrodroid android.permission.ACCESS_FINE_LOCATION
adb shell pm grant com.arlosoft.macrodroid moe.shizuku.manager.permission.API_V23
adb shell pm grant moe.shizuku.privileged.api android.permission.POST_NOTIFICATIONS

# 3. Prevent Doze/battery optimization from killing Shizuku or MacroDroid
adb shell dumpsys deviceidle whitelist +moe.shizuku.privileged.api
adb shell dumpsys deviceidle whitelist +com.arlosoft.macrodroid

# 4. Keep your PC trusted for ADB
adb shell settings put global adb_allowed_connection_time 0
```

Then start Shizuku manually:
- If you tapped **Start via computer → View command** inside Shizuku once:
  ```powershell
  adb shell sh /sdcard/Android/data/moe.shizuku.privileged.api/start.sh
  ```
- Or directly via `pm path` (works without `start.sh`):
  ```powershell
  $p = (adb shell pm path moe.shizuku.privileged.api | Select-String 'base\.apk' | Select-Object -First 1).ToString().Replace('package:','').Replace('base.apk','lib/arm64/libshizuku.so').Trim(); adb shell $p
  ```
  *(Replace `arm64` with `arm` for `armeabi-v7a` phones, or `x86_64`/`x86` for emulators.)*

---

## Step 3: Authorize MacroDroid Inside Shizuku

1. Open **Shizuku** on your phone and confirm it says **Shizuku is running**.
2. Tap **Authorized applications** and toggle **MacroDroid** to **ON**.
3. If MacroDroid was already open before Shizuku started, go to **Settings → Apps → MacroDroid → Force stop**, then reopen MacroDroid.

---

## Step 4: Configure the MacroDroid Automation

### Option A: Import the Sanitized Macro
1. Copy [`macrodroid/Auto-Hotspot-Bluetooth.macro`](../macrodroid/Auto-Hotspot-Bluetooth.macro) to your phone and open/import it in **MacroDroid**.
2. Tap the **Device Connected** trigger and select your paired **Windows PC** (replacing the `YOUR_WINDOWS_PC` placeholder).
3. Save the macro.

### Option B: Build It Manually in 30 Seconds
1. Open **MacroDroid → Add Macro**.
2. **Trigger:** *Connectivity → Bluetooth Event → Device Connected* → select your Windows PC.
3. **Action:** *Connectivity → Hotspot On/Off → Enable HotSpot* → Mechanism: **Use Shizuku**.
4. Name the macro (e.g., `PC Hotspot`) and tap **Save**.
5. Test it with **`⋮` → Test actions**.

### Optional: Smart Hotspot Constraint (Save Battery & Data)
The exported macro intentionally has **no constraints** so you can verify the basic pipeline first. Once it works, add a constraint so the hotspot only turns on when your phone actually needs it:

1. Open your macro in MacroDroid → **Constraints → Add Constraint**.
2. Add **Connectivity → Wi-Fi State → Not Connected** *(optionally also **Wi-Fi Hotspot → Hotspot Off**)*.
3. Save the macro.

Now a PC Bluetooth reconnect while you're already on home/office Wi-Fi won't start the hotspot, while an offline/laptop-only scenario still does.

> Tip: If you want a warning when Shizuku is dead after a reboot, add a second action **Notification → Show Notification** *before* the hotspot action, or check the Shizuku status notification on your phone.

---

## Step 5: Configure Auto-Connect & Auto-Shutoff

1. **On Android:**
   - Go to **Settings → Network & internet → Hotspot & tethering → Wi-Fi hotspot**.
   - Enable **Turn off hotspot automatically** (so the hotspot turns off when your PC disconnects or shuts down).
2. **On Windows 11:**
   - Connect once to your phone’s Wi-Fi hotspot and check **Connect automatically**.
3. **Optional — Make Windows auto-connect Bluetooth on boot/wake:**
   - Open **Phone Link** on Windows 11, link with **Link to Windows** on your phone, and enable the **Calls** tab so Windows maintains an active Bluetooth profile instead of dropping idle phone connections.
   - **Don't want Phone Link?** Use the optional Windows-side helper instead:
     - Double-click [`scripts/Trigger-Hotspot-BT.bat`](../scripts/Trigger-Hotspot-BT.bat) once (picks your paired phone, sends a quick RFCOMM/ACL handshake that fires the MacroDroid trigger).
     - For automatic use when offline, schedule/watch with:
       ```powershell
       powershell -ExecutionPolicy Bypass -File scripts\Trigger-Hotspot-BT.ps1 -DeviceName "YourPhone" -OnlyWhenOffline -Watch -NoPause
       ```
       *(`-DeviceName` is a substring match against your paired Bluetooth device name, e.g. `"Nothing"` or `"Pixel"`; omit it to pick interactively. Add the command to Task Scheduler "At log on"/"On workstation unlock" for a lightweight Phone Link alternative.)*

---

## Daily Recovery (After Phone Reboot or Banking Apps)

Because non-root Shizuku stops if your phone reboots (or if you turn off Developer options for a banking app):
1. Ensure **Developer options** + **USB debugging** are **ON**.
2. Plug in your USB cable and double-click **`Restart-Shizuku.bat`** (or run the manual ADB command above).
3. No cable handy? On a trusted private Wi-Fi/hotspot, double-click **`Restart-Shizuku-Wireless.bat`** (pair once in Android *Wireless debugging*).
4. Still stuck? Run **`Diagnose.bat`** and attach the copied report to a GitHub issue.
