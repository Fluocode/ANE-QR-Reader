package {

    import com.fluocode.ane.barcodescanner.BarcodeFormat;
    import com.fluocode.ane.barcodescanner.BarcodePreviewScaleMode;
    import com.fluocode.ane.barcodescanner.BarcodeScannerANE;
    import com.fluocode.ane.barcodescanner.BarcodeScannerEvent;

    import flash.display.Bitmap;
    import flash.display.Sprite;
    import flash.display.StageAlign;
    import flash.display.StageScaleMode;
    import flash.events.Event;
    import flash.events.MouseEvent;
    import flash.events.PermissionEvent;
    import flash.media.Camera;
    import flash.permissions.PermissionStatus;
    import flash.text.TextField;
    import flash.text.TextFieldAutoSize;
    import flash.text.TextFieldType;
    import flash.text.TextFormat;
    import flash.system.Capabilities;
    import flash.ui.Multitouch;
    import flash.ui.MultitouchInputMode;
    import flash.events.TouchEvent;

    /**
     * Minimal test app for the ANE: start/stop capture and show decoded text.
     */
    public class Main extends Sprite {

        /** Square frame drawn above the native preview (see applyPreviewBounds). */
        [Embed(source="qrSquare.png")]
        private static const QrSquareAsset:Class;

        private static const BTN_H:Number = 64;
        private static const TOP_MARGIN:Number = 12;
        /** Extra space below status bar / notch / Dynamic Island when safeAreaInsets is unavailable. */
        private static const IOS_TOP_FALLBACK:Number = 56;
        /** Max height for the decoded-text area so the camera preview keeps a predictable size. */
        private static const RESULT_MAX_HEIGHT:Number = 160;
        /** Cap preview height (points); avoids a near-fullscreen camera rectangle on tall phones. */
        private static const PREVIEW_MAX_HEIGHT:Number = 320;

        private var _scanner:BarcodeScannerANE;
        private var _result:TextField;
        private var _hint:TextField;
        private var _btnStart:Sprite;
        private var _btnStop:Sprite;
        /** While the system camera permission dialog is open (AIR Camera.requestPermission). */
        private var _cameraPending:Camera;

        public function Main() {
            addEventListener(Event.ADDED_TO_STAGE, onAdded);
        }

        private function onAdded(e:Event):void {
            removeEventListener(Event.ADDED_TO_STAGE, onAdded);
            stage.scaleMode = StageScaleMode.NO_SCALE;
            stage.align = StageAlign.TOP_LEFT;
            if (Multitouch.supportsTouchEvents) {
                Multitouch.inputMode = MultitouchInputMode.TOUCH_POINT;
            }

            _hint = new TextField();
            _hint.selectable = false;
            _hint.defaultTextFormat = fmt(15, 0x333333);
            _hint.autoSize = TextFieldAutoSize.LEFT;
            _hint.text = "ANE: com.fluocode.ane.barcodescanner";
            addChild(_hint);

            _btnStart = makeButton("Start capture", 0x2e7d32);
            if (Multitouch.supportsTouchEvents) {
                _btnStart.addEventListener(TouchEvent.TOUCH_TAP, onStartTouch);
            } else {
                _btnStart.addEventListener(MouseEvent.CLICK, onStartClick);
            }
            addChild(_btnStart);

            _btnStop = makeButton("Stop", 0xc62828);
            if (Multitouch.supportsTouchEvents) {
                _btnStop.addEventListener(TouchEvent.TOUCH_TAP, onStopTouch);
            } else {
                _btnStop.addEventListener(MouseEvent.CLICK, onStopClick);
            }
            addChild(_btnStop);

            _result = new TextField();
            _result.type = TextFieldType.DYNAMIC;
            _result.multiline = true;
            _result.wordWrap = true;
            _result.border = true;
            _result.background = true;
            _result.backgroundColor = 0xffffff;
            _result.defaultTextFormat = fmt(18, 0x000000);
            _result.text = "Decoded value will appear here.";
            addChild(_result);

            stage.addEventListener(Event.RESIZE, onResize);
            layout();
        }

        /** Y offset so controls sit below the system status area (AIR may expose stage.safeAreaInsets). */
        private function topContentInset():Number {
            var inset:Number = 0;
            try {
                if (stage != null && "safeAreaInsets" in stage) {
                    var r:Object = stage["safeAreaInsets"];
                    if (r != null && "top" in r) {
                        inset = Number(r.top);
                    }
                }
            } catch (err:Error) {
            }
            if (inset < 1 && Capabilities.manufacturer.indexOf("iOS") >= 0) {
                inset = IOS_TOP_FALLBACK;
            }
            return inset;
        }

        private function fmt(size:uint, color:uint):TextFormat {
            var tf:TextFormat = new TextFormat("_sans", size, color);
            tf.bold = true;
            return tf;
        }

        private function makeButton(label:String, bg:uint):Sprite {
            var s:Sprite = new Sprite();
            var t:TextField = new TextField();
            t.selectable = false;
            t.mouseEnabled = false;
            t.embedFonts = false;
            t.defaultTextFormat = fmt(22, 0xffffff);
            t.autoSize = TextFieldAutoSize.LEFT;
            t.text = label;
            var padX:Number = 26;
            var textH:Number = 24;
            var padY:Number = (BTN_H - textH) / 2;
            t.x = padX;
            t.y = padY;
            s.graphics.beginFill(bg);
            s.graphics.drawRoundRect(0, 0, t.width + padX * 2, BTN_H, 12, 12);
            s.graphics.endFill();
            s.addChild(t);
            s.buttonMode = true;
            s.mouseChildren = false;
            return s;
        }

        private function onResize(e:Event = null):void {
            layout();
            if (_scanner != null && _scanner.available) {
                applyPreviewBounds();
                applyQrSquareOverlay();
            }
        }

        private function layout():void {
            var w:Number = stage.stageWidth;
            var h:Number = stage.stageHeight;
            if (w < 1 || h < 1) {
                return;
            }

            var topBand:Number = topContentInset() + TOP_MARGIN;

            _hint.x = TOP_MARGIN;
            _hint.y = topBand;

            _btnStart.x = TOP_MARGIN;
            _btnStart.y = _hint.y + _hint.height + TOP_MARGIN;

            var gap:Number = TOP_MARGIN;
            var rowW:Number = _btnStart.width + gap + _btnStop.width + TOP_MARGIN * 2;
            if (rowW <= w) {
                _btnStop.x = _btnStart.x + _btnStart.width + gap;
                _btnStop.y = _btnStart.y;
            } else {
                _btnStop.x = TOP_MARGIN;
                _btnStop.y = _btnStart.y + BTN_H + gap;
            }

            var resultY:Number = Math.max(_btnStart.y, _btnStop.y) + BTN_H + TOP_MARGIN * 2;
            _result.x = TOP_MARGIN;
            _result.y = resultY;
            _result.width = Math.max(100, w - TOP_MARGIN * 2);
            var belowButtons:Number = h - resultY - TOP_MARGIN;
            _result.height = Math.min(RESULT_MAX_HEIGHT, Math.max(80, belowButtons * 0.35));
        }

        private function onStartTouch(e:TouchEvent):void {
            e.stopPropagation();
            onStartClick(null);
        }

        private function onStopTouch(e:TouchEvent):void {
            e.stopPropagation();
            onStopClick(null);
        }

        private function onStartClick(e:MouseEvent):void {
            if (requiresRuntimeCameraPermission()) {
                requestCameraPermissionThenStart();
            } else {
                beginCapture();
            }
        }

        /** Android / iOS need explicit camera permission before the ANE opens Camera2 / AVFoundation. */
        private function requiresRuntimeCameraPermission():Boolean {
            var m:String = Capabilities.manufacturer;
            return m.indexOf("Android") >= 0 || m.indexOf("iOS") >= 0 || m.indexOf("iPhone") >= 0;
        }

        /**
         * Same idea as AskPermissions + Camera: if not granted, request and start capture on PERMISSION_STATUS.
         */
        private function requestCameraPermissionThenStart():void {
            if (!Camera.isSupported) {
                _result.text = "Camera not supported on this device.";
                return;
            }
            var cam:Camera = Camera.getCamera();
            if (cam == null) {
                _result.text = "No camera found.";
                return;
            }

            if (Camera.permissionStatus == PermissionStatus.GRANTED) {
                beginCapture();
                return;
            }

            cancelPendingCameraPermission();
            _cameraPending = cam;

            setStartCaptureEnabled(false);
            _result.text = "Requesting camera permission…";

            cam.addEventListener(PermissionEvent.PERMISSION_STATUS, onCameraPermissionForCapture, false, 0, true);
            try {
                cam.requestPermission();
            } catch (err:Error) {
                cancelPendingCameraPermission();
                _result.text = "Could not request camera permission: " + err.message + "\nTrying capture anyway…";
                beginCapture();
            }
        }

        private function cancelPendingCameraPermission():void {
            if (_cameraPending != null) {
                _cameraPending.removeEventListener(PermissionEvent.PERMISSION_STATUS, onCameraPermissionForCapture);
                _cameraPending = null;
            }
            setStartCaptureEnabled(true);
        }

        private function onCameraPermissionForCapture(e:PermissionEvent):void {
            _cameraPending = null;
            var cam:Camera = e.target as Camera;
            if (cam != null) {
                cam.removeEventListener(PermissionEvent.PERMISSION_STATUS, onCameraPermissionForCapture);
            }
            setStartCaptureEnabled(true);

            if (e.status == PermissionStatus.GRANTED) {
                beginCapture();
            } else {
                _result.text = "Camera permission was not granted (" + String(e.status) + "). "
                    + "Enable Camera for this app in system Settings, then tap Start capture again.";
            }
        }

        private function setStartCaptureEnabled(enabled:Boolean):void {
            _btnStart.mouseEnabled = enabled;
            _btnStart.alpha = enabled ? 1.0 : 0.45;
        }

        /** Starts the barcode ANE after camera permission is OK (or on desktop / without permission API). */
        private function beginCapture():void {
            disposeScanner();
            _scanner = new BarcodeScannerANE();

            if (!_scanner.available) {
                _result.text = "ExtensionContext not created. Is the ANE packaged and <extensionID> in the app descriptor?\n"
                    + "Mobile ANEs usually do not load on desktop.";
                return;
            }

            _scanner.addEventListener(BarcodeScannerEvent.SCAN, onScan);
            _scanner.addEventListener(BarcodeScannerEvent.ERROR, onScanError);
            _scanner.addEventListener(BarcodeScannerEvent.CAMERA_READY, onCameraReady);

            applyPreviewBounds();
            _scanner.clearPreviewCrop();
            _scanner.setPreviewScaleMode(BarcodePreviewScaleMode.FILL);
            applyQrSquareOverlay();
            _scanner.setCameraPosition("back");
            _scanner.startScan(null);

            _result.text = "Capture started (formats: " + BarcodeFormat.ALL + ").\nWaiting for a code…";
        }

        private function applyPreviewBounds():void {
            if (_scanner == null || !_scanner.available) {
                return;
            }
            var w:Number = stage.stageWidth;
            var h:Number = stage.stageHeight;
            var top:Number = _result.y + _result.height + TOP_MARGIN;
            var remaining:Number = h - top - TOP_MARGIN;
            var previewH:Number = Math.min(PREVIEW_MAX_HEIGHT, Math.max(0, remaining));
            //_scanner.setPreviewBounds(0, top, w, previewH, stage.stageWidth, stage.stageHeight);
            _scanner.setPreviewBounds(0, top, w*0.8, w*0.8, stage.stageWidth, stage.stageHeight);
        }

        /** Embeds qrSquare.png and sends it to the ANE overlay (iOS/Android). */
        private function applyQrSquareOverlay():void {
            if (_scanner == null || !_scanner.available) {
                return;
            }
            var bmp:Bitmap = new QrSquareAsset() as Bitmap;
            if (bmp != null && bmp.bitmapData != null) {
                _scanner.setOverlayBitmapData(bmp.bitmapData);
            }
        }

        private function onStopClick(e:MouseEvent):void {
            cancelPendingCameraPermission();
            disposeScanner();
            _result.text = "Capture stopped.";
        }

        private function disposeScanner():void {
            if (_scanner != null) {
                _scanner.removeEventListener(BarcodeScannerEvent.SCAN, onScan);
                _scanner.removeEventListener(BarcodeScannerEvent.ERROR, onScanError);
                _scanner.removeEventListener(BarcodeScannerEvent.CAMERA_READY, onCameraReady);
                _scanner.clearOverlay();
                _scanner.stopScan();
                _scanner.dispose();
                _scanner = null;
            }
        }

        private function onScan(e:BarcodeScannerEvent):void {
            _result.text = e.text != null ? e.text : "(empty)";
        }

        private function onScanError(e:BarcodeScannerEvent):void {
            _result.text = "Error: " + (e.text != null ? e.text : "unknown");
        }

        private function onCameraReady(e:BarcodeScannerEvent):void {
            _result.appendText("\n[cameraReady]");
        }
    }
}
