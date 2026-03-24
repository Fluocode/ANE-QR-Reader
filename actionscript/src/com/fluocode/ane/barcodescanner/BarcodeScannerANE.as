/**
 * ActionScript side of the Fluocode barcode scanner AIR Native Extension (ANE).
 * <p>Native implementations: Android (ZBar, Camera2) and iOS (Vision, AVFoundation).
 * Method names passed through {@link flash.external.ExtensionContext#call} must match
 * the strings registered in the native FRE context.</p>
 *
 * @see BarcodeScannerEvent
 * @see BarcodeFormat
 * @see BarcodePreviewScaleMode
 */
package com.fluocode.ane.barcodescanner {

    import flash.display.BitmapData;
    import flash.display.PNGEncoderOptions;
    import flash.events.EventDispatcher;
    import flash.events.StatusEvent;
    import flash.external.ExtensionContext;
    import flash.geom.Rectangle;
    import flash.system.Capabilities;
    import flash.utils.ByteArray;

    /**
     * Main API facade for the barcode scanner extension. Dispatches {@link BarcodeScannerEvent}
     * instances that mirror native {@code StatusEvent} payloads from the FRE bridge.
     *
     * @eventType com.fluocode.ane.barcodescanner.BarcodeScannerEvent BarcodeScannerEvent.SCAN payload in {@link BarcodeScannerEvent#text}
     * @eventType com.fluocode.ane.barcodescanner.BarcodeScannerEvent BarcodeScannerEvent.ERROR error code or message in {@link BarcodeScannerEvent#text}
     * @eventType com.fluocode.ane.barcodescanner.BarcodeScannerEvent BarcodeScannerEvent.CAMERA_READY emitted when the preview is running after {@link #startScan}
     *
     * @langversion ActionScript 3.0
     * @playerversion AIR 3.0
     *
     * @example
     * <listing version="3.0">
     * var scanner:BarcodeScannerANE = new BarcodeScannerANE();
     * if (scanner.available) {
     *     scanner.addEventListener(BarcodeScannerEvent.SCAN, onScan);
     *     scanner.setPreviewBounds(10, 80, 300, 200, stage.stageWidth, stage.stageHeight);
     *     scanner.startScan();
     * }
     * </listing>
     */
    [Event(name="scan", type="com.fluocode.ane.barcodescanner.BarcodeScannerEvent")]
    [Event(name="error", type="com.fluocode.ane.barcodescanner.BarcodeScannerEvent")]
    [Event(name="cameraReady", type="com.fluocode.ane.barcodescanner.BarcodeScannerEvent")]
    public class BarcodeScannerANE extends EventDispatcher {

        private static const EXT_ID:String = "com.fluocode.ane.barcodescanner";

        private var _ctx:ExtensionContext;

        /**
         * Creates the extension context when the runtime is iOS or Android.
         * If the platform is not supported, {@link #available} stays false.
         */
        public function BarcodeScannerANE() {
            if (!isSupported) {
                return;
            }
            _ctx = ExtensionContext.createExtensionContext(EXT_ID, null);
            if (_ctx) {
                _ctx.addEventListener(StatusEvent.STATUS, onStatus);
            }
        }

        /**
         * Whether this device platform is one the extension targets (iOS or Android).
         *
         * @return {@code true} if the manufacturer string indicates iOS or Android.
         */
        public function get isSupported():Boolean {
            return Capabilities.manufacturer.indexOf("iOS") >= 0 || Capabilities.manufacturer.indexOf("Android") >= 0;
        }

        /**
         * Whether the extension context was created successfully.
         *
         * @return {@code true} if {@link flash.external.ExtensionContext#createExtensionContext} returned non-null.
         */
        public function get available():Boolean {
            return _ctx != null;
        }

        /**
         * Sets the preview rectangle in Stage coordinate space (points).
         * Call before {@link #startScan} so native code can size the camera layer predictably.
         * When {@code stageWidth} and {@code stageHeight} are positive, iOS uses the same
         * uniform scale and letterboxing model as the Stage within the host view.
         *
         * @param x Horizontal origin of the preview in Stage coordinates.
         * @param y Vertical origin of the preview in Stage coordinates.
         * @param width Width of the preview in Stage coordinates.
         * @param height Height of the preview in Stage coordinates.
         * @param stageWidth Optional Stage width after layout (for example {@code stage.stageWidth}).
         * @param stageHeight Optional Stage height after layout (for example {@code stage.stageHeight}).
         */
        public function setPreviewBounds(x:Number, y:Number, width:Number, height:Number, stageWidth:Number = 0, stageHeight:Number = 0):void {
            if (stageWidth > 0 && stageHeight > 0) {
                call("setPreviewBounds", x, y, width, height, stageWidth, stageHeight);
            } else {
                call("setPreviewBounds", x, y, width, height);
            }
        }

        /**
         * Sets how video frames are fitted inside {@link #setPreviewBounds the preview bounds}.
         *
         * @param mode One of the string values defined in {@link BarcodePreviewScaleMode}.
         *
         * @see BarcodePreviewScaleMode
         */
        public function setPreviewScaleMode(mode:String):void {
            call("setPreviewScaleMode", mode);
        }

        /**
         * Crops the camera image used for decoding, in normalized coordinates (0 to 1) over the full frame.
         * There is no stretch; invalid rectangles are clamped on the native side.
         * Works together with {@link #setPreviewScaleMode}; on iOS this maps to preview layer {@code contentsRect}.
         *
         * @param x Left edge of the crop, 0 to 1.
         * @param y Top edge of the crop, 0 to 1.
         * @param width Crop width, 0 to 1.
         * @param height Crop height, 0 to 1.
         */
        public function setPreviewCropNormalized(x:Number, y:Number, width:Number, height:Number):void {
            call("setPreviewCropNormalized", x, y, width, height);
        }

        /**
         * Restores the decode crop to the full frame {@code (0, 0, 1, 1)}.
         */
        public function clearPreviewCrop():void {
            setPreviewCropNormalized(0, 0, 1, 1);
        }

        /**
         * Selects the camera to open.
         *
         * @param position {@code "back"} for rear camera or {@code "front"} for user-facing camera.
         */
        public function setCameraPosition(position:String):void {
            call("setCameraPosition", position);
        }

        /**
         * Sets a PNG overlay drawn above the camera preview in the same coordinate space as the preview.
         * Fully transparent pixels show the live preview. Pass {@code null} or use {@link #clearOverlay} to remove.
         *
         * @param bytes Raw PNG file bytes. Alpha channel is preserved.
         */
        public function setOverlayPNG(bytes:ByteArray):void {
            if (!_ctx) {
                return;
            }
            if (bytes == null || bytes.length == 0) {
                call("clearOverlay");
                return;
            }
            _ctx.call("setOverlayPNG", bytes);
        }

        /**
         * Encodes {@code source} as PNG and calls {@link #setOverlayPNG}.
         *
         * @param source Bitmap to draw as overlay, or {@code null} to clear.
         */
        public function setOverlayBitmapData(source:BitmapData):void {
            if (!source) {
                call("clearOverlay");
                return;
            }
            var opts:PNGEncoderOptions = new PNGEncoderOptions();
            var ba:ByteArray = source.encode(new Rectangle(0, 0, source.width, source.height), opts);
            setOverlayPNG(ba);
        }

        /**
         * Removes the PNG overlay if one was set.
         */
        public function clearOverlay():void {
            call("clearOverlay");
        }

        /**
         * Starts the camera and barcode decoding pipeline.
         *
         * @param formats Symbology tokens (see {@link BarcodeFormat}), or {@code null} / empty vector to request
         *         all symbologies supported by the active native implementation.
         */
        public function startScan(formats:Vector.<String> = null):void {
            if (formats == null || formats.length == 0) {
                call("startScan", BarcodeFormat.ALL);
            } else {
                var s:String = "";
                for (var i:int = 0; i < formats.length; i++) {
                    if (i > 0) {
                        s += ",";
                    }
                    s += formats[i];
                }
                call("startScan", s);
            }
        }

        /**
         * Stops the camera session and tears down the native preview UI.
         */
        public function stopScan():void {
            call("stopScan");
        }

        /**
         * Releases the {@link flash.external.ExtensionContext} and removes status listeners.
         * Call when the scanner is no longer needed.
         */
        public function dispose():void {
            if (_ctx) {
                _ctx.removeEventListener(StatusEvent.STATUS, onStatus);
                _ctx.dispose();
                _ctx = null;
            }
        }

        private function call(methodName:String, ...args):void {
            if (!_ctx) {
                return;
            }
            _ctx.call.apply(_ctx, [methodName].concat(args));
        }

        private function onStatus(e:StatusEvent):void {
            if (e.code == "scan") {
                dispatchEvent(new BarcodeScannerEvent(BarcodeScannerEvent.SCAN, e.level, null, null));
            } else if (e.code == "error") {
                dispatchEvent(new BarcodeScannerEvent(BarcodeScannerEvent.ERROR, e.level, null, null));
            } else if (e.code == "cameraReady") {
                dispatchEvent(new BarcodeScannerEvent(BarcodeScannerEvent.CAMERA_READY, null, null, null));
            }
        }
    }
}
