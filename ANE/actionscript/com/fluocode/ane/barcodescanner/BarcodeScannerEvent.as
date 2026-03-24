package com.fluocode.ane.barcodescanner {

    import flash.events.Event;

    public class BarcodeScannerEvent extends Event {

        public static const SCAN:String = "scan";
        public static const ERROR:String = "error";
        public static const CAMERA_READY:String = "cameraReady";

        public var text:String;
        public var format:String;
        public var rawBytes:Vector.<int>;

        public function BarcodeScannerEvent(type:String, text:String = null, format:String = null, rawBytes:Vector.<int> = null) {
            super(type);
            this.text = text;
            this.format = format;
            this.rawBytes = rawBytes;
        }

        override public function clone():Event {
            return new BarcodeScannerEvent(type, text, format, rawBytes);
        }
    }
}
