package com.fluocode.ane.barcodescanner;

import net.sourceforge.zbar.Config;
import net.sourceforge.zbar.ImageScanner;
import net.sourceforge.zbar.Symbol;

/**
 * Configures {@link ImageScanner} from comma-separated format tokens sent by ActionScript.
 * Tokens without a matching ZBar symbology in this library (for example Aztec and Data Matrix)
 * do not turn on a decoder.
 */
final class ZbarFormatConfigurator {

    private ZbarFormatConfigurator() {
    }

    static ImageScanner createForFormats(String formats) {
        ImageScanner scanner = new ImageScanner();
        scanner.setConfig(0, Config.X_DENSITY, 1);
        scanner.setConfig(0, Config.Y_DENSITY, 1);
        scanner.setConfig(0, Config.ENABLE, 0);

        String f = formats != null ? formats.trim().toLowerCase() : "all";
        if (f.isEmpty() || "all".equals(f)) {
            enableAllSupported(scanner);
            return scanner;
        }

        String[] parts = formats.split(",");
        boolean any = false;
        for (String raw : parts) {
            String s = raw.trim().toLowerCase();
            if (s.isEmpty()) {
                continue;
            }
            any |= enableToken(scanner, s);
        }
        if (!any) {
            scanner.setConfig(Symbol.QRCODE, Config.ENABLE, 1);
        }
        return scanner;
    }

    private static void enableAllSupported(ImageScanner scanner) {
        scanner.setConfig(Symbol.QRCODE, Config.ENABLE, 1);
        scanner.setConfig(Symbol.PDF417, Config.ENABLE, 1);
        scanner.setConfig(Symbol.CODE128, Config.ENABLE, 1);
        scanner.setConfig(Symbol.CODE39, Config.ENABLE, 1);
        scanner.setConfig(Symbol.CODE93, Config.ENABLE, 1);
        scanner.setConfig(Symbol.CODABAR, Config.ENABLE, 1);
        scanner.setConfig(Symbol.EAN13, Config.ENABLE, 1);
        scanner.setConfig(Symbol.EAN8, Config.ENABLE, 1);
        scanner.setConfig(Symbol.I25, Config.ENABLE, 1);
        scanner.setConfig(Symbol.UPCA, Config.ENABLE, 1);
        scanner.setConfig(Symbol.UPCE, Config.ENABLE, 1);
        scanner.setConfig(Symbol.ISBN13, Config.ENABLE, 1);
        scanner.setConfig(Symbol.ISBN10, Config.ENABLE, 1);
        scanner.setConfig(Symbol.DATABAR, Config.ENABLE, 1);
        scanner.setConfig(Symbol.DATABAR_EXP, Config.ENABLE, 1);
    }

    /**
     * @return true if a ZBar symbology was enabled for this token
     */
    private static boolean enableToken(ImageScanner scanner, String s) {
        if ("qr".equals(s)) {
            scanner.setConfig(Symbol.QRCODE, Config.ENABLE, 1);
            return true;
        }
        if ("pdf417".equals(s)) {
            scanner.setConfig(Symbol.PDF417, Config.ENABLE, 1);
            return true;
        }
        if ("code128".equals(s)) {
            scanner.setConfig(Symbol.CODE128, Config.ENABLE, 1);
            return true;
        }
        if ("code39".equals(s)) {
            scanner.setConfig(Symbol.CODE39, Config.ENABLE, 1);
            return true;
        }
        if ("code93".equals(s)) {
            scanner.setConfig(Symbol.CODE93, Config.ENABLE, 1);
            return true;
        }
        if ("codabar".equals(s)) {
            scanner.setConfig(Symbol.CODABAR, Config.ENABLE, 1);
            return true;
        }
        if ("ean13".equals(s)) {
            scanner.setConfig(Symbol.EAN13, Config.ENABLE, 1);
            return true;
        }
        if ("ean8".equals(s)) {
            scanner.setConfig(Symbol.EAN8, Config.ENABLE, 1);
            return true;
        }
        if ("itf".equals(s)) {
            scanner.setConfig(Symbol.I25, Config.ENABLE, 1);
            return true;
        }
        if ("upca".equals(s)) {
            scanner.setConfig(Symbol.UPCA, Config.ENABLE, 1);
            return true;
        }
        if ("upce".equals(s)) {
            scanner.setConfig(Symbol.UPCE, Config.ENABLE, 1);
            return true;
        }
        if ("aztec".equals(s) || "datamatrix".equals(s)) {
            return false;
        }
        return false;
    }
}
