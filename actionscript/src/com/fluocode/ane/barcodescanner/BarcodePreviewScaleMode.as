/**
 * Scale mode strings for {@link BarcodeScannerANE#setPreviewScaleMode}.
 * <p>Controls how the camera image is fitted inside the rectangle defined by
 * {@link BarcodeScannerANE#setPreviewBounds}. Native implementations use uniform scaling
 * (no non-uniform stretch).</p>
 *
 * @see BarcodeScannerANE#setPreviewScaleMode()
 */
package com.fluocode.ane.barcodescanner {

    /**
     * Preview scaling / gravity constants passed to the native layer.
     *
     * @langversion ActionScript 3.0
     * @playerversion AIR 3.0
     */
    public final class BarcodePreviewScaleMode {

        /**
         * Fit the entire image inside the preview bounds; empty areas may show letterboxing or pillarboxing.
         */
        public static const LETTERBOX:String = "letterbox";

        /**
         * Uniform scale then crop overflow so the preview bounds are completely filled (edges may be trimmed).
         */
        public static const FILL:String = "fill";

        /**
         * Same behavior as {@link #FILL}: uniform scale with crop to fill the preview bounds.
         */
        public static const TRIM:String = "trim";

        /**
         * Same as {@link #LETTERBOX} in the current native implementation.
         */
        public static const FIT_WIDTH:String = "fitWidth";

        /**
         * Same as {@link #LETTERBOX} in the current native implementation.
         */
        public static const FIT_HEIGHT:String = "fitHeight";
    }
}
