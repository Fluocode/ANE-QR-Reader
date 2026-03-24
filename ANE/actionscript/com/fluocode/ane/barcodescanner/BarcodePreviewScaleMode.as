package com.fluocode.ane.barcodescanner {

    /**
     * How camera frames are fitted inside setPreviewBounds (no stretch in any mode).
     * LETTERBOX: fit entire image in the rect (may pillarbox/letterbox with black bars).
     * FILL / TRIM: uniform scale then crop overflow so the preview rect is filled (trim edges).
     * FIT_WIDTH / FIT_HEIGHT: same as letterbox in the current native implementation.
     */
    public final class BarcodePreviewScaleMode {

        public static const LETTERBOX:String = "letterbox";
        public static const FILL:String = "fill";
        /** Same gravity as FILL — scale uniformly and crop (trim) to fill the preview bounds. */
        public static const TRIM:String = "trim";
        public static const FIT_WIDTH:String = "fitWidth";
        public static const FIT_HEIGHT:String = "fitHeight";
    }
}
