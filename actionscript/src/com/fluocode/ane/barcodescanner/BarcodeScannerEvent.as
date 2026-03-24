/**
 * Events dispatched by {@link BarcodeScannerANE} after translating native status events.
 */
package com.fluocode.ane.barcodescanner {

    import flash.events.Event;

    /**
     * Event type dispatched by {@link BarcodeScannerANE} for scan results, errors, and camera readiness.
     * <p>For {@link #SCAN} and {@link #ERROR}, {@link #text} carries the payload string from native code
     * (decoded barcode text or an error token / message). {@link #format} and {@link #rawBytes} are reserved
     * for future use and may be {@code null}.</p>
     *
     * @langversion ActionScript 3.0
     * @playerversion AIR 3.0
     *
     * @see BarcodeScannerANE
     */
    public class BarcodeScannerEvent extends Event {

        /** Event type: a barcode was decoded. {@link #text} holds the decoded string. */
        public static const SCAN:String = "scan";

        /** Event type: native layer reported an error. {@link #text} holds an error code or message. */
        public static const ERROR:String = "error";

        /** Event type: camera preview is active and ready. */
        public static const CAMERA_READY:String = "cameraReady";

        /**
         * Decoded payload for {@link #SCAN}, or error information for {@link #ERROR}. Unused for {@link #CAMERA_READY}.
         */
        public var text:String;

        /**
         * Optional normalized symbology hint (reserved; may be {@code null} in current builds).
         */
        public var format:String;

        /**
         * Optional raw bytes of the decoded symbol (reserved; may be {@code null} in current builds).
         */
        public var rawBytes:Vector.<int>;

        /**
         * Creates a new event instance.
         *
         * @param type Event type; should be one of {@link #SCAN}, {@link #ERROR}, or {@link #CAMERA_READY}.
         * @param text Decoded text, error string, or {@code null} for {@link #CAMERA_READY}.
         * @param format Reserved symbology field, or {@code null}.
         * @param rawBytes Reserved raw payload, or {@code null}.
         */
        public function BarcodeScannerEvent(type:String, text:String = null, format:String = null, rawBytes:Vector.<int> = null) {
            super(type);
            this.text = text;
            this.format = format;
            this.rawBytes = rawBytes;
        }

        /**
         * @inheritDoc
         *
         * @return A duplicate of this event with the same field values.
         */
        override public function clone():Event {
            return new BarcodeScannerEvent(type, text, format, rawBytes);
        }
    }
}
