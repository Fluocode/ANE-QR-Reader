package com.fluocode.ane.barcodescanner;

import android.app.Activity;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Color;
import android.graphics.Rect;
import android.graphics.drawable.BitmapDrawable;
import android.os.Build;
import android.view.Gravity;
import android.view.SurfaceView;
import android.view.View;
import android.view.ViewGroup;
import android.widget.FrameLayout;
import android.widget.ImageView;

import com.adobe.fre.FREContext;

/**
 * Hosts a camera {@link SurfaceView} composited above the AIR Stage using
 * {@link SurfaceView#setZOrderMediaOverlay(boolean)} plus an {@link ImageView} for optional PNG overlays.
 */
final class ScannerOverlayUi {

    private final FREContext freContext;

    private FrameLayout container;
    private SurfaceView surfaceView;
    private ImageView overlayImage;
    private ScannerCamera2Session cameraSession;

    private double stageW;
    private double stageH;
    private double previewX;
    private double previewY;
    private double previewW;
    private double previewH;
    private boolean boundsSet;
    private boolean useFrontCamera;
    private String previewScaleMode = "letterbox";

    private double cropNx;
    private double cropNy;
    private double cropNw = 1.0;
    private double cropNh = 1.0;

    ScannerOverlayUi(FREContext freContext) {
        this.freContext = freContext;
    }

    void setPreviewBounds(double x, double y, double w, double h, double sw, double sh) {
        runOnUi(() -> {
            previewX = x;
            previewY = y;
            previewW = w;
            previewH = h;
            stageW = sw;
            stageH = sh;
            boundsSet = w >= 1.0 && h >= 1.0;
            ensureContainer();
            if (container != null) {
                applyLayout();
                container.setVisibility(View.VISIBLE);
            }
        });
    }

    void setCameraPosition(String pos) {
        if (pos == null) {
            return;
        }
        String p = pos.toLowerCase();
        useFrontCamera = p.contains("front");
        runOnUi(() -> {
            if (cameraSession != null) {
                cameraSession.setUseFrontCamera(useFrontCamera);
            }
        });
    }

    void setPreviewScaleMode(String mode) {
        if (mode == null || mode.isEmpty()) {
            return;
        }
        String m = mode.toLowerCase();
        if (!m.equals("fill") && !m.equals("trim") && !m.equals("letterbox")
                && !m.equals("fitwidth") && !m.equals("fitheight")) {
            m = "letterbox";
        }
        String prev = previewScaleMode;
        previewScaleMode = m;
        if (prev.equals(m)) {
            return;
        }
        runOnUi(() -> {
            if (cameraSession != null) {
                cameraSession.setPreviewScaleMode(previewScaleMode);
            }
        });
    }

    void setPreviewCropNormalized(double x, double y, double width, double height) {
        double nx = clamp01(x);
        double ny = clamp01(y);
        double nw = Math.max(0.0, width);
        double nh = Math.max(0.0, height);
        if (nx + nw > 1.0) {
            nw = 1.0 - nx;
        }
        if (ny + nh > 1.0) {
            nh = 1.0 - ny;
        }
        if (nw < 1e-6 || nh < 1e-6) {
            nx = 0;
            ny = 0;
            nw = 1;
            nh = 1;
        }
        cropNx = nx;
        cropNy = ny;
        cropNw = nw;
        cropNh = nh;
        runOnUi(() -> {
            if (cameraSession != null) {
                cameraSession.setPreviewCropNormalized(cropNx, cropNy, cropNw, cropNh);
            }
        });
    }

    private static double clamp01(double v) {
        if (v < 0) {
            return 0;
        }
        if (v > 1) {
            return 1;
        }
        return v;
    }

    void startCameraPreview(String formats) {
        runOnUi(() -> {
            ensureContainer();
            applyLayout();
            if (surfaceView == null || activity() == null) {
                return;
            }
            if (cameraSession == null) {
                cameraSession = new ScannerCamera2Session(activity(), freContext, surfaceView);
                cameraSession.setUseFrontCamera(useFrontCamera);
                cameraSession.setPreviewScaleMode(previewScaleMode);
                cameraSession.setPreviewCropNormalized(cropNx, cropNy, cropNw, cropNh);
            }
            cameraSession.setScanFormats(formats);
            cameraSession.startCamera();
        });
    }

    void stopCameraPreview() {
        runOnUi(() -> {
            if (cameraSession != null) {
                cameraSession.stopCamera();
                cameraSession = null;
            }
            if (overlayImage != null) {
                Bitmap old = getBitmapFromImageView(overlayImage);
                overlayImage.setImageBitmap(null);
                overlayImage.setVisibility(View.GONE);
                if (old != null && !old.isRecycled()) {
                    old.recycle();
                }
            }
            overlayImage = null;
            surfaceView = null;
            if (container != null && container.getParent() instanceof ViewGroup) {
                ((ViewGroup) container.getParent()).removeView(container);
            }
            container = null;
        });
    }

    void setOverlayPng(byte[] png) {
        if (png == null || png.length == 0) {
            clearOverlay();
            return;
        }
        new Thread(() -> {
            BitmapFactory.Options opts = new BitmapFactory.Options();
            opts.inPreferredConfig = Bitmap.Config.ARGB_8888;
            Bitmap bmp = BitmapFactory.decodeByteArray(png, 0, png.length, opts);
            runOnUi(() -> {
                ensureContainer();
                if (overlayImage == null || container == null) {
                    return;
                }
                Bitmap old = getBitmapFromImageView(overlayImage);
                overlayImage.setImageBitmap(bmp);
                if (old != null && old != bmp && !old.isRecycled()) {
                    old.recycle();
                }
                boolean ok = bmp != null;
                overlayImage.setVisibility(ok ? View.VISIBLE : View.GONE);
                if (ok) {
                    overlayImage.bringToFront();
                }
                container.setVisibility(View.VISIBLE);
            });
        }, "BarcodeScanner-overlay-decode").start();
    }

    void clearOverlay() {
        runOnUi(() -> {
            if (overlayImage != null) {
                Bitmap old = getBitmapFromImageView(overlayImage);
                overlayImage.setImageBitmap(null);
                overlayImage.setVisibility(View.GONE);
                if (old != null && !old.isRecycled()) {
                    old.recycle();
                }
            }
        });
    }

    void dispose() {
        runOnUi(() -> {
            if (cameraSession != null) {
                cameraSession.dispose();
                cameraSession = null;
            }
            if (overlayImage != null) {
                Bitmap old = getBitmapFromImageView(overlayImage);
                overlayImage.setImageBitmap(null);
                if (old != null && !old.isRecycled()) {
                    old.recycle();
                }
            }
            overlayImage = null;
            surfaceView = null;
            if (container != null && container.getParent() instanceof ViewGroup) {
                ((ViewGroup) container.getParent()).removeView(container);
            }
            container = null;
        });
    }

    private static Bitmap getBitmapFromImageView(ImageView iv) {
        if (iv.getDrawable() instanceof BitmapDrawable) {
            return ((BitmapDrawable) iv.getDrawable()).getBitmap();
        }
        return null;
    }

    private Activity activity() {
        try {
            return freContext.getActivity();
        } catch (Exception e) {
            return null;
        }
    }

    private void runOnUi(Runnable r) {
        Activity a = activity();
        if (a == null || a.isFinishing()) {
            return;
        }
        a.runOnUiThread(r);
    }

    private void ensureContainer() {
        Activity a = activity();
        if (a == null || a.isFinishing()) {
            return;
        }
        ViewGroup content = a.findViewById(android.R.id.content);
        if (content == null) {
            return;
        }
        if (container != null && container.getParent() == content) {
            applyLayout();
            bringContainerForward(content);
            return;
        }
        int hw = content.getWidth();
        int hh = content.getHeight();
        if (hw < 2 || hh < 2) {
            content.post(this::ensureContainer);
            return;
        }

        container = new FrameLayout(a);
        container.setClipChildren(true);
        container.setBackgroundColor(Color.TRANSPARENT);
        container.setClickable(false);
        container.setFocusable(false);

        surfaceView = new SurfaceView(a);
        // Media overlay keeps the camera surface above the Stage. Avoid setZOrderOnTop(true): it would place
        // the surface above sibling views, so the PNG overlay ImageView would render underneath the video.
        surfaceView.setZOrderMediaOverlay(true);
        surfaceView.setClickable(false);
        surfaceView.setFocusable(false);

        overlayImage = new ImageView(a);
        overlayImage.setScaleType(ImageView.ScaleType.FIT_CENTER);
        overlayImage.setBackgroundColor(Color.TRANSPARENT);
        overlayImage.setClickable(false);
        overlayImage.setFocusable(false);
        overlayImage.setFocusableInTouchMode(false);
        overlayImage.setVisibility(View.GONE);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
            overlayImage.setElevation(8f);
        }

        FrameLayout.LayoutParams svLp = new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT);
        container.addView(surfaceView, svLp);

        FrameLayout.LayoutParams ivLp = new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT);
        container.addView(overlayImage, ivLp);
        overlayImage.bringToFront();

        Rect r = computeOverlayRect(hw, hh);
        FrameLayout.LayoutParams lp = new FrameLayout.LayoutParams(r.width(), r.height());
        lp.leftMargin = r.left;
        lp.topMargin = r.top;
        lp.gravity = Gravity.TOP | Gravity.START;
        content.addView(container, lp);
        container.setVisibility(boundsSet ? View.VISIBLE : View.GONE);
        bringContainerForward(content);
    }

    private void bringContainerForward(ViewGroup content) {
        if (container == null || content == null) {
            return;
        }
        container.bringToFront();
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
            container.setElevation(8f);
        }
        content.invalidate();
    }

    private void applyLayout() {
        Activity a = activity();
        if (a == null || container == null) {
            return;
        }
        ViewGroup content = a.findViewById(android.R.id.content);
        if (content == null) {
            return;
        }
        int hw = content.getWidth();
        int hh = content.getHeight();
        if (hw < 2 || hh < 2) {
            content.post(this::applyLayout);
            return;
        }

        Rect r = computeOverlayRect(hw, hh);
        FrameLayout.LayoutParams lp = (FrameLayout.LayoutParams) container.getLayoutParams();
        if (lp == null) {
            lp = new FrameLayout.LayoutParams(r.width(), r.height());
        } else {
            lp.width = r.width();
            lp.height = r.height();
        }
        lp.leftMargin = r.left;
        lp.topMargin = r.top;
        lp.gravity = Gravity.TOP | Gravity.START;
        container.setLayoutParams(lp);
        bringContainerForward(content);
        if (overlayImage != null && overlayImage.getVisibility() == View.VISIBLE) {
            overlayImage.bringToFront();
        }
        if (cameraSession != null) {
            cameraSession.refreshPreviewTransform();
        }
    }

    private Rect computeOverlayRect(int hostW, int hostH) {
        if (boundsSet) {
            return mapStageRect(previewX, previewY, previewW, previewH, hostW, hostH);
        }
        int ph = (int) Math.min(280, Math.max(160, hostH * 0.36));
        int top = Math.max(0, hostH - ph - 16);
        return new Rect(0, top, hostW, top + ph);
    }

    private Rect mapStageRect(double sx, double sy, double sw, double sh, int hostW, int hostH) {
        if (stageW > 0.5 && stageH > 0.5) {
            double scale = Math.min(hostW / stageW, hostH / stageH);
            double offsetX = (hostW - stageW * scale) * 0.5;
            double offsetY = (hostH - stageH * scale) * 0.5;
            int left = (int) Math.round(offsetX + sx * scale);
            int top = (int) Math.round(offsetY + sy * scale);
            int width = (int) Math.round(sw * scale);
            int height = (int) Math.round(sh * scale);
            Rect out = new Rect(left, top, left + width, top + height);
            out.intersect(0, 0, hostW, hostH);
            return out;
        }
        int left = (int) Math.round(sx);
        int top = (int) Math.round(sy);
        int width = (int) Math.round(sw);
        int height = (int) Math.round(sh);
        Rect out = new Rect(left, top, left + width, top + height);
        out.intersect(0, 0, hostW, hostH);
        return out;
    }
}
