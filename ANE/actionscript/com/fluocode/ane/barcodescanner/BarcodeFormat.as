package com.fluocode.ane.barcodescanner {

    /**
     * Symbology ids passed to startScan (iOS: Vision; Android: ZBar where available).
     * Omit or pass null for "all supported".
     */
    public final class BarcodeFormat {

        public static const ALL:String = "all";
        public static const QR_CODE:String = "qr";
        public static const AZTEC:String = "aztec";
        public static const DATA_MATRIX:String = "dataMatrix";
        public static const PDF417:String = "pdf417";
        public static const CODE_128:String = "code128";
        public static const CODE_39:String = "code39";
        public static const CODE_93:String = "code93";
        public static const CODABAR:String = "codabar";
        public static const EAN_13:String = "ean13";
        public static const EAN_8:String = "ean8";
        public static const ITF:String = "itf";
        public static const UPC_A:String = "upca";
        public static const UPC_E:String = "upce";
    }
}
