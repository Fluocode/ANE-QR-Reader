/**
 * String tokens used with {@link BarcodeScannerANE#startScan} to restrict symbologies.
 * <p>Each constant is the value passed to native code (comma-separated when multiple).
 * iOS maps these to Vision barcode symbologies; Android maps them to ZBar where the decoder supports them.</p>
 *
 * @see BarcodeScannerANE#startScan()
 */
package com.fluocode.ane.barcodescanner {

    /**
     * Utility class holding barcode format identifier strings. Not meant to be instantiated.
     *
     * @langversion ActionScript 3.0
     * @playerversion AIR 3.0
     */
    public final class BarcodeFormat {

        /** Request all symbologies supported by the current native implementation. */
        public static const ALL:String = "all";

        /** QR Code. */
        public static const QR_CODE:String = "qr";

        /** Aztec code (platform-dependent native support). */
        public static const AZTEC:String = "aztec";

        /** Data Matrix (platform-dependent native support). */
        public static const DATA_MATRIX:String = "dataMatrix";

        /** PDF417. */
        public static const PDF417:String = "pdf417";

        /** Code 128. */
        public static const CODE_128:String = "code128";

        /** Code 39. */
        public static const CODE_39:String = "code39";

        /** Code 93. */
        public static const CODE_93:String = "code93";

        /** Codabar. */
        public static const CODABAR:String = "codabar";

        /** EAN-13. */
        public static const EAN_13:String = "ean13";

        /** EAN-8. */
        public static const EAN_8:String = "ean8";

        /** Interleaved 2 of 5 (ITF). */
        public static const ITF:String = "itf";

        /** UPC-A. */
        public static const UPC_A:String = "upca";

        /** UPC-E. */
        public static const UPC_E:String = "upce";
    }
}
