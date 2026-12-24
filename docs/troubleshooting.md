# Troubleshooting

Every issue documented below was encountered and resolved while building this setup on a **Nothing Phone (4a) Pro (Android 17)** and **Windows 11**.

---

### 1. `SSLV3_ALERT_CERTIFICATE_UNKNOWN` in Shizuku Wireless Debugging

**Symptoms:**
- Starting Shizuku over Wireless Debugging fails with:
  `javax.net.ssl.SSLProtocolException: Read error ... SSLV3_ALERT_CERTIFICATE_UNKNOWN`
- Often happens on PG / hostel / hotel / public Wi-Fi networks that use **AP/Client Isolation**, or with an outdated Play Store Shizuku build.

**Fix:**
1. Skip Wireless Debugging completely and start Shizuku over **USB ADB** using [`scripts/Restart-Shizuku.bat`](../scripts/Restart-Shizuku.bat).
2. *(Optional wireless alternative)*: Don’t use isolated PG/public Wi-Fi—connect your phone to a trusted private hotspot (e.g., Windows Mobile Hotspot shared from another connection) and use [`scripts/Restart-Shizuku-Wireless.bat`](../scripts/Restart-Shizuku-Wireless.bat) with the latest `thedjchi/Shizuku` APK.

---

### 2. MacroDroid says `"The macro requires permission to be granted to access Shizuku"` & Shizuku shows `0` Authorized Apps

**Symptoms:**
- Shizuku says **Running**, and Android Settings → MacroDroid → Additional permissions → **Access Shizuku** is already allowed.
- Yet Shizuku’s **Authorized applications** list stays empty, and `logcat` shows `BinderSender` never sends the binder to MacroDroid.

**Root Cause:**
- On **Android 17**, official `RikkaApps/Shizuku` (`v13.6.0`, `targetSdk=36`) has an compatibility bug where client apps cannot bind or appear in Authorized Apps.

**Fix:**
1. Uninstall `RikkaApps/Shizuku` completely.
2. Install **`thedjchi/Shizuku` (`v13.7.0` or newer)** from [GitHub Releases](https://github.com/thedjchi/Shizuku/releases).
3. Run [`scripts/Setup-MacroDroid-Perms.bat`](../scripts/Setup-MacroDroid-Perms.bat) and [`scripts/Restart-Shizuku.bat`](../scripts/Restart-Shizuku.bat).
4. Force-stop MacroDroid once (`Settings → Apps → MacroDroid → Force stop`), reopen it, and authorize MacroDroid inside Shizuku.

---

### 3. `start.sh: No such file or directory` when starting Shizuku via ADB

**Symptoms:**
- Running `adb shell sh /sdcard/Android/data/moe.shizuku.privileged.api/start.sh` fails because Shizuku hasn’t generated `start.sh` yet.

**Fix:**
- Use [`scripts/Restart-Shizuku.bat`](../scripts/Restart-Shizuku.bat), which dynamically resolves `libshizuku.so` via `adb shell pm path moe.shizuku.privileged.api` and falls back to `start.sh` if needed.
- Or inside Shizuku, tap **Start by connecting to a computer → View command** once so it writes `start.sh`.

---

### 4. Shizuku stops when unplugging the USB cable

**Fix:**
1. Go to **Developer options → Default USB configuration** and set it to **No data transfer**.
2. Set **Disable adb authorization timeout** to **ON**.
3. Set Battery usage for both **Shizuku** and **MacroDroid** to **Unrestricted**.

---

### 5. Banking / UPI apps refuse to open with Developer options or USB debugging ON

**Why:**
- Many banking and payment apps check if Developer options or USB debugging is enabled and block access until turned off.
- Turning either switch OFF immediately stops Shizuku (expected Android security behavior).

**Recovery workflow:**
1. Turn Developer options / USB debugging OFF while using your banking app.
2. When done, turn **Developer options + USB debugging** back **ON**.
3. Plug into your PC for 5 seconds and double-click [`scripts/Restart-Shizuku.bat`](../scripts/Restart-Shizuku.bat).
4. Prefer no cable? Use [`scripts/Restart-Shizuku-Wireless.bat`](../scripts/Restart-Shizuku-Wireless.bat) on a trusted private Wi-Fi/hotspot (pair once under Android *Wireless debugging*).

---

### 6. Windows Bluetooth keeps disconnecting from the phone after a few seconds

**Why:**
- Unlike Bluetooth headphones (which hold an active audio stream), Windows drops idle phone Bluetooth connections after a few seconds and does not auto-reconnect on boot unless an active service uses it.

**Fix:**
1. **Enable Phone Link Calls:** Open **Phone Link** on Windows 11 → link your phone → set up the **Calls** tab so Windows maintains a Bluetooth profile and auto-connects on wake/boot.
2. **Disable Bluetooth power-saving on Windows:**
   - Open **Device Manager → Bluetooth → Realtek Bluetooth Adapter → Properties → Power Management**.
   - Uncheck *"Allow the computer to turn off this device to save power"*.
3. Remember: your hotspot macro only needs the initial 1–2 second Bluetooth connection handshake to fire—once the Wi-Fi hotspot is on, Windows switches to Wi-Fi.
4. **Don't use Phone Link?** Use [`scripts/Trigger-Hotspot-BT.bat`](../scripts/Trigger-Hotspot-BT.bat) (single nudge) or run `scripts\Trigger-Hotspot-BT.ps1 -DeviceName "<PhoneName>" -OnlyWhenOffline -Watch -NoPause` as a lightweight background watcher.

---

### 7. Multiple Android devices connected / wrong device targeted

**Why:**
- `adb` refuses to run shell commands when more than one device (emulator, WSA, second phone) is attached: `error: more than one device/emulator`.

**Fix:**
- The updated scripts show a numbered picker when multiple authorized devices are connected.
- For unattended/scripted use, pass the serial explicitly:
  ```powershell
  .\scripts\Restart-Shizuku.ps1 -Serial R5CT12345AB
  ```

---

### 8. Something is off and you're not sure which step failed

Run [`scripts/Diagnose.bat`](../scripts/Diagnose.bat). It prints:
- Windows build, ADB path/version, Bluetooth adapters, Wi-Fi state
- Connected phone model / Android version / SDK / ABI (serial masked)
- Shizuku installed + version + running state, and warns about the Android 17 `v13.6.x` bug
- MacroDroid installed + each required permission (`granted=true/false`)
- Battery whitelist state for Shizuku/MacroDroid and `adb_allowed_connection_time`

The report is copied to your clipboard—paste it directly into a GitHub issue. Use `-Unmasked` only if you intentionally want the raw serial included in your own local copy.
