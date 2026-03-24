# 📷 Barcode Scanner ANE

A **Adobe AIR Native Extension** that adds live camera barcode scanning to **iOS** and **Android** apps. Your ActionScript code receives decoded text through standard events—no web views or third-party SDK accounts required for basic use.

---

## ✨ What it does

| Platform | Scanning engine | Preview |
|----------|-----------------|--------|
| **iOS** | Apple Vision + AVFoundation | Video preview + optional PNG overlay |
| **Android** | ZBar (Camera2, YUV frames) | Video preview + optional PNG overlay |

Use `BarcodeFormat` constants (or the string tokens in **section 4**) with `startScan`, or pass **`BarcodeFormat.ALL`** / call `startScan()` with no arguments so the native layer enables its full set. Decode coverage differs slightly by platform—see the notes in section 4.

---

## 1. Add the extension to your app

**1.** Add the ANE to your AIR project like any other native extension (link it in your IDE or project settings).

**2.** In your **application descriptor** (`*-app.xml`), declare the extension:

```xml
<extensions>
    <extensionID>com.fluocode.ane.barcodescanner</extensionID>
</extensions>
```

Use the same `extensionID` as in the ANE’s `extension.xml` (`com.fluocode.ane.barcodescanner`).

**3.** Add the ANE SWC (or include the ActionScript sources) so classes such as `BarcodeScannerANE` compile into your SWF.

---

## 2. Android: manifest additions

Merge the following into **`<android><manifestAdditions>`** (inside `<![CDATA[ ... ]]>`). Adjust the `application` attributes to match your project if needed.

```xml
<manifest android:installLocation="auto">
    <uses-permission android:name="android.permission.CAMERA"/>
    <uses-feature android:name="android.hardware.camera" android:required="false"/>
    <uses-feature android:name="android.hardware.camera.autofocus" android:required="false"/>
    <application>
        <!-- your existing application attributes -->
    </application>
</manifest>
```

- **`CAMERA`** is required for the live preview and decoding.
- Camera / autofocus features are often set **`required="false"`** so the app can install on devices without a camera (handle errors in your UI if you need a hard requirement).

---

## 3. iOS: Info.plist additions

In **`<iPhone><InfoAdditions>`** (CDATA), provide a **camera usage** string. iOS shows it in the system permission dialog.

```xml
<key>NSCameraUsageDescription</key>
<string>We use the camera to scan barcodes and QR codes.</string>
```

Replace the `<string>` text with a short, user-facing explanation of **why** your app needs the camera.

Optional: restrict supported device families with `UIDeviceFamily` if your app is phone- or tablet-only.

---

## 4. Barcode formats (`BarcodeFormat`)

These are **all** identifiers exposed in ActionScript. Each constant’s **value** is what native code receives (comma-separated when you pass several in a `Vector`).

| # | `BarcodeFormat` constant | String token | Notes |
|---|---------------------------|--------------|--------|
| 1 | `ALL` | `all` | Enable every symbology the current platform’s decoder supports. |
| 2 | `QR_CODE` | `qr` | QR Code. |
| 3 | `AZTEC` | `aztec` | Aztec. **iOS:** Vision. **Android (ZBar):** not available in this ANE’s ZBar build—filtering by Aztec alone will not open a matching decoder. |
| 4 | `DATA_MATRIX` | `dataMatrix` | Data Matrix. **iOS:** Vision. **Android (ZBar):** not available in this ANE’s ZBar build—same caveat as Aztec. |
| 5 | `PDF417` | `pdf417` | PDF417. |
| 6 | `CODE_128` | `code128` | Code 128. |
| 7 | `CODE_39` | `code39` | Code 39. |
| 8 | `CODE_93` | `code93` | Code 93. |
| 9 | `CODABAR` | `codabar` | Codabar. |
| 10 | `EAN_13` | `ean13` | EAN-13. |
| 11 | `EAN_8` | `ean8` | EAN-8. |
| 12 | `ITF` | `itf` | Interleaved 2 of 5 (iOS maps to ITF-14 in Vision). |
| 13 | `UPC_A` | `upca` | UPC-A (iOS maps via EAN-13 in Vision). |
| 14 | `UPC_E` | `upce` | UPC-E. |

**Empty filter list:** if `startScan` receives no formats, the extension behaves like **`ALL`**.

**Android + Aztec / Data Matrix:** requesting only those tokens does not enable a ZBar symbology in this project; use **`ALL`** or other listed 1D/2D types for Android, or rely on iOS for Aztec / Data Matrix.

---

## 5. API snippets (ActionScript 3)

Import the package:

```actionscript
import com.fluocode.ane.barcodescanner.BarcodeScannerANE;
import com.fluocode.ane.barcodescanner.BarcodeScannerEvent;
import com.fluocode.ane.barcodescanner.BarcodeFormat;
import com.fluocode.ane.barcodescanner.BarcodePreviewScaleMode;
```

### 🔌 Create and check availability

```actionscript
var scanner:BarcodeScannerANE = new BarcodeScannerANE();
if (!scanner.available) {
    trace("Extension not loaded or unsupported platform");
    return;
}
```

### 📡 Events

```actionscript
scanner.addEventListener(BarcodeScannerEvent.SCAN, onScan);
scanner.addEventListener(BarcodeScannerEvent.ERROR, onError);
scanner.addEventListener(BarcodeScannerEvent.CAMERA_READY, onReady);

function onScan(e:BarcodeScannerEvent):void {
    trace("Decoded:", e.text);
}

function onError(e:BarcodeScannerEvent):void {
    trace("Error:", e.text);
}

function onReady(e:BarcodeScannerEvent):void {
    trace("Camera preview is running");
}
```

### 🖼 Preview bounds (Stage coordinates)

Call **before** `startScan`. Pass Stage size so the native layer can align the preview with AIR’s letterboxing.

```actionscript
scanner.setPreviewBounds(16, 120, 280, 200, stage.stageWidth, stage.stageHeight);
```

### 📐 Preview scale mode

```actionscript
scanner.setPreviewScaleMode(BarcodePreviewScaleMode.LETTERBOX);
// or: FILL, TRIM, FIT_WIDTH, FIT_HEIGHT
```

### ✂️ Normalized crop (decode region, 0–1)

```actionscript
scanner.setPreviewCropNormalized(0.1, 0.2, 0.8, 0.6);
scanner.clearPreviewCrop(); // full frame: (0,0,1,1)
```

### 📷 Camera facing

```actionscript
scanner.setCameraPosition("back");
scanner.setCameraPosition("front");
```

### 🎨 PNG overlay (optional)

```actionscript
import flash.utils.ByteArray;

var png:ByteArray = /* load or embed PNG bytes */;
scanner.setOverlayPNG(png);

// or from BitmapData:
import flash.display.BitmapData;
scanner.setOverlayBitmapData(myBitmapData);

scanner.clearOverlay();
```

### ▶️ Start and stop scanning

On **iOS and Android**, request **camera permission** before this (see **section 7**), or the session may fail with `camera_denied` or similar.

**All** supported formats (platform-dependent):

```actionscript
scanner.startScan();
```

**Specific** formats (use `BarcodeFormat` constants):

```actionscript
import com.fluocode.ane.barcodescanner.BarcodeFormat;

var formats:Vector.<String> = new Vector.<String>();
formats.push(BarcodeFormat.QR_CODE);
formats.push(BarcodeFormat.EAN_13);
scanner.startScan(formats);
```

```actionscript
scanner.stopScan();
```

### 🧹 Dispose

```actionscript
scanner.removeEventListener(BarcodeScannerEvent.SCAN, onScan);
scanner.removeEventListener(BarcodeScannerEvent.ERROR, onError);
scanner.removeEventListener(BarcodeScannerEvent.CAMERA_READY, onReady);
scanner.dispose();
```

### 🏷 Preview scale mode constants

`BarcodeFormat` values are listed in **section 4** (full table). Preview fitting modes:

```actionscript
BarcodePreviewScaleMode.LETTERBOX;
BarcodePreviewScaleMode.FILL;
BarcodePreviewScaleMode.TRIM;
BarcodePreviewScaleMode.FIT_WIDTH;
BarcodePreviewScaleMode.FIT_HEIGHT;
```

---

## 6. API keys and cloud credentials

**None required.** Scanning runs **on-device** (Vision on iOS, ZBar on Android). You do **not** need Google Cloud API keys, Firebase setup, or similar services for the extension to work.

If you add your own network services on top of scanned text, configure those separately in your app.

---

## 7. 📸 Camera permission (required)

The ANE talks to the **system camera** (`Camera2` on Android, `AVFoundation` on iOS). **You must grant camera access** or the preview and decoder will not start (you will typically get errors such as `camera_denied` or a native failure).

- Declaring `CAMERA` in the manifest and `NSCameraUsageDescription` in the plist **is not enough** on current phones: the user still has to approve at **runtime** (Android 6+ and iOS).
- **Always** request permission **before** calling `setPreviewBounds` / `startScan`, or immediately after the user taps your “Scan” action.

| Platform | Declarations (see sections 2 and 3) | Runtime |
|----------|-------------------------|--------|
| **Android** | `CAMERA` in manifest | User must allow when prompted (or in Settings). |
| **iOS** | `NSCameraUsageDescription` | Same: system dialog or Settings. |

### Request permission in ActionScript (same pattern as the test app)

Use the **AIR** `Camera` API: `Camera.permissionStatus`, `Camera.requestPermission()`, and `PermissionEvent.PERMISSION_STATUS`. That lines up with the OS dialog; then start the ANE when status is `GRANTED`.

```actionscript
import flash.events.PermissionEvent;
import flash.media.Camera;
import flash.permissions.PermissionStatus;
import flash.system.Capabilities;

/** Mobile builds need an explicit grant before Camera2 / AVFoundation is usable. */
private function requiresRuntimeCameraPermission():Boolean {
    var m:String = Capabilities.manufacturer;
    return m.indexOf("Android") >= 0 || m.indexOf("iOS") >= 0 || m.indexOf("iPhone") >= 0;
}

/** Call instead of starting the scanner directly when `requiresRuntimeCameraPermission()` is true. */
private function requestCameraPermissionThenStart():void {
    if (!Camera.isSupported) {
        trace("Camera not supported");
        return;
    }
    var cam:Camera = Camera.getCamera();
    if (cam == null) {
        trace("No camera");
        return;
    }
    if (Camera.permissionStatus == PermissionStatus.GRANTED) {
        startBarcodeFlow(); // your code: new BarcodeScannerANE(), bounds, startScan, etc.
        return;
    }
    cam.addEventListener(PermissionEvent.PERMISSION_STATUS, onCameraPermissionStatus, false, 0, true);
    try {
        cam.requestPermission();
    } catch (err:Error) {
        cam.removeEventListener(PermissionEvent.PERMISSION_STATUS, onCameraPermissionStatus);
        trace("requestPermission failed: " + err.message);
        startBarcodeFlow(); // optional fallback (try ANE anyway), as in the test project
    }
}

private function onCameraPermissionStatus(e:PermissionEvent):void {
    var cam:Camera = e.target as Camera;
    if (cam != null) {
        cam.removeEventListener(PermissionEvent.PERMISSION_STATUS, onCameraPermissionStatus);
    }
    if (e.status == PermissionStatus.GRANTED) {
        startBarcodeFlow();
    } else {
        trace("Camera permission not granted: " + String(e.status));
        // Tell the user to enable Camera in system Settings, then try again
    }
}
```

Replace `startBarcodeFlow()` with whatever creates your `BarcodeScannerANE`, sets bounds, and calls `startScan()`.

---

## 📄 License

Refer to the repository license file if one is provided; third-party native components (e.g. ZBar bindings) may carry their own notices.

***
If You like what I make please donate:
[![Foo](https://www.paypalobjects.com/en_GB/i/btn/btn_donate_SM.gif)](https://www.paypal.com/cgi-bin/webscr?cmd=_s-xclick&hosted_button_id=4QBWVDKEVRL46)
*** 