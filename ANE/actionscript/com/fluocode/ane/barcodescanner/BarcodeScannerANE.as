package com.fluocode.ane.barcodescanner {

    /**
     * ActionScript facade: compiles to the SWC/SWF that ADT packs as the ANE “default” platform.
     * Native work is done in:
     *   - android/library/... (Java FREExtension + FREContext → BarcodeScannerANE.jar)
     *   - ios/BarcodeScannerANE.mm (FRE initializers + C callables → libBarcodeScannerANE.a in Xcode)
     * Method names passed to ExtensionContext.call() must match the strings registered on each side.
     */
    import flash.display.BitmapData;
    import flash.display.PNGEncoderOptions;
    import flash.events.EventDispatcher;
    import flash.events.StatusEvent;
    import flash.external.ExtensionContext;
    import flash.geom.Rectangle;
    import flash.system.Capabilities;
    import flash.utils.ByteArray;

    [Event(name="scan", type="com.fluocode.ane.barcodescanner.BarcodeScannerEvent")]
    [Event(name="error", type="com.fluocode.ane.barcodescanner.BarcodeScannerEvent")]
    [Event(name="cameraReady", type="com.fluocode.ane.barcodescanner.BarcodeScannerEvent")]

    public class BarcodeScannerANE extends EventDispatcher {

        private static const EXT_ID:String = "com.fluocode.ane.barcodescanner";

        private var _ctx:ExtensionContext;

        public function BarcodeScannerANE() {
            if (!isSupported) {
                return;
            }
            _ctx = ExtensionContext.createExtensionContext(EXT_ID, null);
            if (_ctx) {
                _ctx.addEventListener(StatusEvent.STATUS, onStatus);
            }
        }

        public function get isSupported():Boolean {
            return Capabilities.manufacturer.indexOf("iOS") >= 0 || Capabilities.manufacturer.indexOf("Android") >= 0;
        }

        public function get available():Boolean {
            return _ctx != null;
        }

        /**
         * Preview rectangle in Stage coordinates (points). Call before startScan
         * so native can size the camera layer without stretching the image.
         * Pass stageWidth and stageHeight (use stage.stageWidth and stage.stageHeight after layout)
         * so iOS maps your rect with the same uniform scale + letterboxing AIR uses for the Stage.
         */
        public function setPreviewBounds(x:Number, y:Number, width:Number, height:Number, stageWidth:Number = 0, stageHeight:Number = 0):void {
            if (stageWidth > 0 && stageHeight > 0) {
                call("setPreviewBounds", x, y, width, height, stageWidth, stageHeight);
            } else {
                call("setPreviewBounds", x, y, width, height);
            }
        }

        /**
         * @see BarcodePreviewScaleMode
         */
        public function setPreviewScaleMode(mode:String):void {
            call("setPreviewScaleMode", mode);
        }

        /**
         * Further crop the camera buffer inside the preview (no stretch). Rectangle in normalized
         * coordinates (0–1) over the full video frame. Use (0,0,1,1) for the full frame.
         * Works best with setPreviewScaleMode(FILL); iOS sets CALayer.contentsRect on the preview layer.
         */
        public function setPreviewCropNormalized(x:Number, y:Number, width:Number, height:Number):void {
            call("setPreviewCropNormalized", x, y, width, height);
        }

        /** Resets setPreviewCropNormalized to the full video frame. */
        public function clearPreviewCrop():void {
            setPreviewCropNormalized(0, 0, 1, 1);
        }

        /** "back" | "front" */
        public function setCameraPosition(position:String):void {
            call("setCameraPosition", position);
        }

        /**
         * Decoded PNG drawn above the camera preview (same coordinate system as preview).
         * Pass null or empty bytes to clear. Alpha in PNG is preserved.
         * Native: FREAcquireByteArray → UIImage / BitmapFactory; layer z-order above preview.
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

        /** Encodes the full bitmap as PNG and calls setOverlayPNG. */
        public function setOverlayBitmapData(source:BitmapData):void {
            if (!source) {
                call("clearOverlay");
                return;
            }
            var opts:PNGEncoderOptions = new PNGEncoderOptions();
            var ba:ByteArray = source.encode(new Rectangle(0, 0, source.width, source.height), opts);
            setOverlayPNG(ba);
        }

        public function clearOverlay():void {
            call("clearOverlay");
        }

        /**
         * @param formats BarcodeFormat constants, or null / empty for all supported.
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

        public function stopScan():void {
            call("stopScan");
        }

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
