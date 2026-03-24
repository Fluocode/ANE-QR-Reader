package com.fluocode.ane.barcodescanner;

import com.adobe.fre.FREByteArray;
import com.adobe.fre.FREContext;
import com.adobe.fre.FREFunction;
import com.adobe.fre.FREObject;

import java.nio.ByteBuffer;
import java.util.HashMap;
import java.util.Map;

/**
 * FRE context: maps each native function name to the implementation invoked from ActionScript
 * through {@code ExtensionContext.call}.
 */
public class BarcodeScannerContext extends FREContext {

    private final ScannerOverlayUi overlayUi = new ScannerOverlayUi(this);

    public BarcodeScannerContext() {
    }

    @Override
    public void dispose() {
        overlayUi.dispose();
    }

    @Override
    public Map<String, FREFunction> getFunctions() {
        Map<String, FREFunction> map = new HashMap<>();
        map.put("setPreviewBounds", new SetPreviewBounds());
        map.put("setPreviewScaleMode", new SetPreviewScaleMode());
        map.put("setPreviewCropNormalized", new SetPreviewCropNormalized());
        map.put("setCameraPosition", new SetCameraPosition());
        map.put("setOverlayPNG", new SetOverlayPNG());
        map.put("clearOverlay", new ClearOverlay());
        map.put("startScan", new StartScan());
        map.put("stopScan", new StopScan());
        return map;
    }

    private static final class SetPreviewBounds implements FREFunction {
        @Override
        public FREObject call(FREContext ctx, FREObject[] args) {
            if (args == null || args.length < 4) {
                return null;
            }
            try {
                double x = args[0].getAsDouble();
                double y = args[1].getAsDouble();
                double w = args[2].getAsDouble();
                double h = args[3].getAsDouble();
                double stageW = 0;
                double stageH = 0;
                if (args.length >= 6) {
                    stageW = args[4].getAsDouble();
                    stageH = args[5].getAsDouble();
                }
                ((BarcodeScannerContext) ctx).overlayUi.setPreviewBounds(x, y, w, h, stageW, stageH);
            } catch (Exception ignored) {
            }
            return null;
        }
    }

    private static final class SetPreviewScaleMode implements FREFunction {
        @Override
        public FREObject call(FREContext ctx, FREObject[] args) {
            if (args == null || args.length < 1) {
                return null;
            }
            try {
                String mode = args[0].getAsString();
                ((BarcodeScannerContext) ctx).overlayUi.setPreviewScaleMode(mode);
            } catch (Exception ignored) {
            }
            return null;
        }
    }

    private static final class SetPreviewCropNormalized implements FREFunction {
        @Override
        public FREObject call(FREContext ctx, FREObject[] args) {
            if (args == null || args.length < 4) {
                return null;
            }
            try {
                double x = args[0].getAsDouble();
                double y = args[1].getAsDouble();
                double w = args[2].getAsDouble();
                double h = args[3].getAsDouble();
                ((BarcodeScannerContext) ctx).overlayUi.setPreviewCropNormalized(x, y, w, h);
            } catch (Exception ignored) {
            }
            return null;
        }
    }

    private static final class SetCameraPosition implements FREFunction {
        @Override
        public FREObject call(FREContext ctx, FREObject[] args) {
            if (args == null || args.length < 1) {
                return null;
            }
            try {
                String pos = args[0].getAsString();
                ((BarcodeScannerContext) ctx).overlayUi.setCameraPosition(pos);
            } catch (Exception ignored) {
            }
            return null;
        }
    }

    private static final class SetOverlayPNG implements FREFunction {
        @Override
        public FREObject call(FREContext ctx, FREObject[] args) {
            if (args == null || args.length < 1) {
                return null;
            }
            if (!(args[0] instanceof FREByteArray)) {
                return null;
            }
            FREByteArray ba = (FREByteArray) args[0];
            try {
                ba.acquire();
                long lenLong = ba.getLength();
                if (lenLong < 0 || lenLong > Integer.MAX_VALUE) {
                    return null;
                }
                int len = (int) lenLong;
                ByteBuffer bb = ba.getBytes();
                byte[] png = new byte[len];
                bb.get(png);
                ((BarcodeScannerContext) ctx).overlayUi.setOverlayPng(png);
            } catch (Exception ignored) {
            } finally {
                try {
                    ba.release();
                } catch (Exception ignored) {
                }
            }
            return null;
        }
    }

    private static final class ClearOverlay implements FREFunction {
        @Override
        public FREObject call(FREContext ctx, FREObject[] args) {
            try {
                ((BarcodeScannerContext) ctx).overlayUi.clearOverlay();
            } catch (Exception ignored) {
            }
            return null;
        }
    }

    private static final class StartScan implements FREFunction {
        @Override
        public FREObject call(FREContext ctx, FREObject[] args) {
            if (args == null || args.length < 1) {
                return null;
            }
            try {
                String formats = args[0].getAsString();
                ((BarcodeScannerContext) ctx).overlayUi.startCameraPreview(formats);
            } catch (Exception ignored) {
            }
            return null;
        }
    }

    private static final class StopScan implements FREFunction {
        @Override
        public FREObject call(FREContext ctx, FREObject[] args) {
            try {
                ((BarcodeScannerContext) ctx).overlayUi.stopCameraPreview();
            } catch (Exception ignored) {
            }
            return null;
        }
    }
}
