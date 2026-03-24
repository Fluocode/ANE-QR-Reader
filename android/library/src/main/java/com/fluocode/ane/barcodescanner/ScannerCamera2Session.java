package com.fluocode.ane.barcodescanner;

import android.Manifest;
import android.app.Activity;
import android.content.pm.PackageManager;
import android.graphics.ImageFormat;
import android.hardware.camera2.CameraAccessException;
import android.hardware.camera2.CameraCaptureSession;
import android.hardware.camera2.CameraCharacteristics;
import android.hardware.camera2.CameraDevice;
import android.hardware.camera2.CameraManager;
import android.hardware.camera2.CaptureRequest;
import android.hardware.camera2.params.StreamConfigurationMap;
import android.media.Image;
import android.media.ImageReader;
import android.os.Build;
import android.os.Handler;
import android.os.HandlerThread;
import android.os.SystemClock;
import android.util.Size;
import android.view.Surface;
import android.view.SurfaceHolder;
import android.view.SurfaceView;

import com.adobe.fre.FREContext;

import net.sourceforge.zbar.ImageScanner;
import net.sourceforge.zbar.Symbol;
import net.sourceforge.zbar.SymbolSet;

import java.util.Arrays;
import java.util.Collections;
import java.util.Comparator;
import java.util.List;

/**
 * Camera2 capture session: preview output to a {@link SurfaceView} and YUV analysis frames for ZBar
 * via {@link ImageScanner}.
 */
final class ScannerCamera2Session implements SurfaceHolder.Callback {

    private static final long ANALYZE_INTERVAL_MS = 280L;
    private static final long SAME_PAYLOAD_DEBOUNCE_MS = 750L;

    private final Activity activity;
    private final FREContext freContext;
    private final SurfaceView surfaceView;

    private HandlerThread backgroundThread;
    private Handler backgroundHandler;

    private String cameraId;
    private CameraDevice cameraDevice;
    private CameraCaptureSession captureSession;
    private CaptureRequest.Builder previewRequestBuilder;
    private Size previewSize;
    private Size yuvSize;
    private boolean useFrontCamera;

    private volatile String scanFormats = "all";
    private ImageReader imageReader;
    private ImageScanner imageScanner;
    private long lastAnalyzeMs;
    private String lastEmittedPayload;
    private long lastEmitPayloadMs;
    @SuppressWarnings("FieldCanBeLocal")
    private String previewScaleMode = "letterbox";
    private double cropNx;
    private double cropNy;
    private double cropNw = 1.0;
    private double cropNh = 1.0;

    private boolean started;
    private volatile boolean cameraOpening;

    ScannerCamera2Session(Activity activity, FREContext freContext, SurfaceView surfaceView) {
        this.activity = activity;
        this.freContext = freContext;
        this.surfaceView = surfaceView;
    }

    void setUseFrontCamera(boolean front) {
        this.useFrontCamera = front;
    }

    void setScanFormats(String formats) {
        this.scanFormats = formats != null ? formats : "all";
        if (backgroundHandler != null) {
            backgroundHandler.post(this::rebuildScannerFromFormats);
        }
    }

    /**
     * Records the scale mode string ({@code letterbox}, {@code fill}, …) from the ActionScript API.
     */
    void setPreviewScaleMode(String mode) {
        if (mode != null && !mode.isEmpty()) {
            previewScaleMode = mode;
        }
    }

    /**
     * Sets the normalized crop rectangle (0–1) over the full camera frame used when building luminance
     * for {@link ImageScanner}.
     */
    void setPreviewCropNormalized(double x, double y, double w, double h) {
        cropNx = x;
        cropNy = y;
        cropNw = w;
        cropNh = h;
    }

    void startCamera() {
        if (activity == null || activity.isFinishing()) {
            return;
        }
        if (!hasCameraPermission()) {
            dispatchError("camera_denied");
            return;
        }
        started = true;
        startBackgroundThread();
        surfaceView.getHolder().addCallback(this);
    }

    void stopCamera() {
        started = false;
        try {
            surfaceView.getHolder().removeCallback(this);
        } catch (Throwable ignored) {
        }
        closeCamera();
        stopBackgroundThread();
    }

    void dispose() {
        stopCamera();
    }

    void refreshPreviewTransform() {
        activity.runOnUiThread(() -> {
            if (started && cameraDevice != null && previewSize != null) {
                SurfaceHolder h = surfaceView.getHolder();
                if (h.getSurface() != null && h.getSurface().isValid()) {
                    try {
                        h.setFixedSize(previewSize.getWidth(), previewSize.getHeight());
                    } catch (Exception ignored) {
                    }
                }
            }
        });
    }

    @Override
    public void surfaceCreated(SurfaceHolder holder) {
        if (!started || backgroundHandler == null) {
            return;
        }
        final int vw = surfaceView.getWidth();
        final int vh = surfaceView.getHeight();
        backgroundHandler.post(() -> openCamera(holder, vw, vh));
    }

    @Override
    public void surfaceChanged(SurfaceHolder holder, int format, int width, int height) {
    }

    @Override
    public void surfaceDestroyed(SurfaceHolder holder) {
        closeCamera();
    }

    private boolean hasCameraPermission() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            return activity.checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED;
        }
        return true;
    }

    private void dispatchError(String msg) {
        final String payload = msg != null ? msg : "";
        activity.runOnUiThread(() -> {
            if (activity.isFinishing()) {
                return;
            }
            try {
                freContext.dispatchStatusEventAsync("error", payload);
            } catch (Throwable ignored) {
            }
        });
    }

    private void dispatchScan(String text) {
        if (text == null || text.isEmpty()) {
            return;
        }
        long now = SystemClock.elapsedRealtime();
        if (text.equals(lastEmittedPayload) && lastEmitPayloadMs > 0
                && (now - lastEmitPayloadMs) < SAME_PAYLOAD_DEBOUNCE_MS) {
            return;
        }
        lastEmittedPayload = text;
        lastEmitPayloadMs = now;
        final String payload = text;
        activity.runOnUiThread(() -> {
            if (activity.isFinishing()) {
                return;
            }
            try {
                freContext.dispatchStatusEventAsync("scan", payload);
            } catch (Throwable ignored) {
            }
        });
    }

    private void dispatchCameraReady() {
        activity.runOnUiThread(() -> {
            if (activity.isFinishing()) {
                return;
            }
            try {
                freContext.dispatchStatusEventAsync("cameraReady", "ok");
            } catch (Throwable ignored) {
            }
        });
    }

    private void openCamera(SurfaceHolder holder, int viewW, int viewH) {
        if (!started || backgroundHandler == null) {
            return;
        }
        synchronized (this) {
            if (cameraDevice != null || cameraOpening) {
                return;
            }
            cameraOpening = true;
        }
        CameraManager manager = (CameraManager) activity.getSystemService(Activity.CAMERA_SERVICE);
        if (manager == null) {
            synchronized (this) {
                cameraOpening = false;
            }
            dispatchError("no_device");
            return;
        }
        try {
            cameraId = pickCameraId(manager);
            StreamConfigurationMap map = manager.getCameraCharacteristics(cameraId)
                    .get(CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP);
            if (map == null) {
                synchronized (this) {
                    cameraOpening = false;
                }
                dispatchError("no_device");
                return;
            }
            Size[] sizes = getPreviewSizes(map);
            if (sizes == null || sizes.length == 0) {
                synchronized (this) {
                    cameraOpening = false;
                }
                dispatchError("no_device");
                return;
            }
            int vw = viewW > 1 ? viewW : 1280;
            int vh = viewH > 1 ? viewH : 720;
            previewSize = chooseOptimalSize(sizes, Math.max(vw, 320), Math.max(vh, 240));
            yuvSize = chooseYuvSize(map.getOutputSizes(ImageFormat.YUV_420_888), previewSize);
            try {
                holder.setFixedSize(previewSize.getWidth(), previewSize.getHeight());
            } catch (Exception ignored) {
            }

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                if (activity.checkSelfPermission(Manifest.permission.CAMERA) != PackageManager.PERMISSION_GRANTED) {
                    synchronized (this) {
                        cameraOpening = false;
                    }
                    dispatchError("camera_denied");
                    return;
                }
            }
            manager.openCamera(cameraId, stateCallback, backgroundHandler);
        } catch (CameraAccessException e) {
            synchronized (this) {
                cameraOpening = false;
            }
            dispatchError(e.getMessage() != null ? e.getMessage() : "camera_open_failed");
        } catch (SecurityException e) {
            synchronized (this) {
                cameraOpening = false;
            }
            dispatchError(e.getMessage() != null ? e.getMessage() : "camera_open_failed");
        }
    }

    private static Size[] getPreviewSizes(StreamConfigurationMap map) {
        Size[] out = null;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            try {
                out = map.getOutputSizes(SurfaceHolder.class);
            } catch (Throwable ignored) {
            }
        }
        if (out == null || out.length == 0) {
            out = map.getOutputSizes(android.graphics.SurfaceTexture.class);
        }
        return out;
    }

    private static Size chooseYuvSize(Size[] yuvSizes, Size previewSize) {
        if (yuvSizes == null || yuvSizes.length == 0) {
            return null;
        }
        long targetArea = Math.min(640L * 480L, Math.max(320L * 240L,
                (long) previewSize.getWidth() * previewSize.getHeight() / 4));
        Size best = null;
        long bestDiff = Long.MAX_VALUE;
        for (Size s : yuvSizes) {
            long area = (long) s.getWidth() * s.getHeight();
            if (area > 1280L * 720L) {
                continue;
            }
            long diff = Math.abs(area - targetArea);
            if (diff < bestDiff) {
                bestDiff = diff;
                best = s;
            }
        }
        if (best != null) {
            return best;
        }
        return Collections.max(Arrays.asList(yuvSizes), new CompareSizesByArea());
    }

    private String pickCameraId(CameraManager manager) throws CameraAccessException {
        String[] ids = manager.getCameraIdList();
        int want = useFrontCamera
                ? CameraCharacteristics.LENS_FACING_FRONT
                : CameraCharacteristics.LENS_FACING_BACK;
        for (String id : ids) {
            CameraCharacteristics c = manager.getCameraCharacteristics(id);
            Integer facing = c.get(CameraCharacteristics.LENS_FACING);
            if (facing != null && facing == want) {
                return id;
            }
        }
        return ids.length > 0 ? ids[0] : "0";
    }

    private static Size chooseOptimalSize(Size[] choices, int viewW, int viewH) {
        return Collections.max(Arrays.asList(choices), new CompareSizesByArea());
    }

    private static class CompareSizesByArea implements Comparator<Size> {
        @Override
        public int compare(Size a, Size b) {
            return Long.signum((long) a.getWidth() * a.getHeight() - (long) b.getWidth() * b.getHeight());
        }
    }

    private final CameraDevice.StateCallback stateCallback = new CameraDevice.StateCallback() {
        @Override
        public void onOpened(CameraDevice camera) {
            synchronized (ScannerCamera2Session.this) {
                cameraOpening = false;
                cameraDevice = camera;
            }
            if (backgroundHandler != null) {
                backgroundHandler.post(() -> createCameraPreviewSession(surfaceView.getHolder()));
            }
        }

        @Override
        public void onDisconnected(CameraDevice camera) {
            camera.close();
            synchronized (ScannerCamera2Session.this) {
                cameraDevice = null;
            }
        }

        @Override
        public void onError(CameraDevice camera, int error) {
            camera.close();
            synchronized (ScannerCamera2Session.this) {
                cameraDevice = null;
                cameraOpening = false;
            }
            dispatchError("camera_error_" + error);
        }
    };

    private void releaseImageReader() {
        if (imageReader != null) {
            try {
                imageReader.close();
            } catch (Exception ignored) {
            }
            imageReader = null;
        }
    }

    private void releaseImageScanner() {
        if (imageScanner != null) {
            try {
                imageScanner.destroy();
            } catch (Exception ignored) {
            }
            imageScanner = null;
        }
    }

    private void rebuildScannerFromFormats() {
        synchronized (this) {
            releaseImageScanner();
            imageScanner = ZbarFormatConfigurator.createForFormats(scanFormats);
        }
    }

    private int computeImageRotationDegrees() {
        try {
            CameraManager manager = (CameraManager) activity.getSystemService(Activity.CAMERA_SERVICE);
            if (manager == null || cameraId == null) {
                return 0;
            }
            CameraCharacteristics c = manager.getCameraCharacteristics(cameraId);
            Integer sensorOrientation = c.get(CameraCharacteristics.SENSOR_ORIENTATION);
            Integer facing = c.get(CameraCharacteristics.LENS_FACING);
            int sensor = sensorOrientation != null ? sensorOrientation : 0;
            int rotation = activity.getWindowManager().getDefaultDisplay().getRotation();
            int degrees = 0;
            switch (rotation) {
                case Surface.ROTATION_0:
                    degrees = 0;
                    break;
                case Surface.ROTATION_90:
                    degrees = 90;
                    break;
                case Surface.ROTATION_180:
                    degrees = 180;
                    break;
                case Surface.ROTATION_270:
                    degrees = 270;
                    break;
                default:
                    break;
            }
            boolean front = facing != null && facing == CameraCharacteristics.LENS_FACING_FRONT;
            int result;
            if (front) {
                result = (sensor + degrees) % 360;
                result = (360 - result) % 360;
            } else {
                result = (sensor - degrees + 360) % 360;
            }
            return result;
        } catch (Throwable ignored) {
            return 0;
        }
    }

    private void createCameraPreviewSession(SurfaceHolder holder) {
        if (cameraDevice == null || holder == null) {
            return;
        }
        Surface surface = holder.getSurface();
        if (surface == null || !surface.isValid()) {
            return;
        }
        releaseImageReader();
        rebuildScannerFromFormats();

        if (yuvSize == null) {
            dispatchError("no_yuv_output");
            try {
                cameraDevice.createCaptureSession(
                        Collections.singletonList(surface),
                        new CameraCaptureSession.StateCallback() {
                            @Override
                            public void onConfigured(CameraCaptureSession session) {
                                if (!started || cameraDevice == null) {
                                    return;
                                }
                                captureSession = session;
                                try {
                                    previewRequestBuilder = cameraDevice.createCaptureRequest(CameraDevice.TEMPLATE_PREVIEW);
                                    previewRequestBuilder.addTarget(surface);
                                    session.setRepeatingRequest(
                                            previewRequestBuilder.build(),
                                            null,
                                            backgroundHandler);
                                    dispatchCameraReady();
                                } catch (CameraAccessException e) {
                                    dispatchError(e.getMessage() != null ? e.getMessage() : "preview_failed");
                                }
                            }

                            @Override
                            public void onConfigureFailed(CameraCaptureSession session) {
                                try {
                                    session.close();
                                } catch (Exception ignored) {
                                }
                                dispatchError("session_configure_failed");
                                closeCamera();
                            }
                        },
                        backgroundHandler
                );
            } catch (CameraAccessException e) {
                dispatchError(e.getMessage() != null ? e.getMessage() : "session_failed");
            }
            return;
        }

        imageReader = ImageReader.newInstance(
                yuvSize.getWidth(),
                yuvSize.getHeight(),
                ImageFormat.YUV_420_888,
                2);
        imageReader.setOnImageAvailableListener(this::onYuvImageAvailable, backgroundHandler);

        Surface yuvSurface = imageReader.getSurface();
        List<Surface> outputs = Arrays.asList(surface, yuvSurface);

        try {
            cameraDevice.createCaptureSession(
                    outputs,
                    new CameraCaptureSession.StateCallback() {
                        @Override
                        public void onConfigured(CameraCaptureSession session) {
                            if (!started || cameraDevice == null) {
                                return;
                            }
                            captureSession = session;
                            try {
                                previewRequestBuilder = cameraDevice.createCaptureRequest(CameraDevice.TEMPLATE_PREVIEW);
                                previewRequestBuilder.addTarget(surface);
                                previewRequestBuilder.addTarget(yuvSurface);
                                session.setRepeatingRequest(
                                        previewRequestBuilder.build(),
                                        null,
                                        backgroundHandler);
                                dispatchCameraReady();
                            } catch (CameraAccessException e) {
                                dispatchError(e.getMessage() != null ? e.getMessage() : "preview_failed");
                            }
                        }

                        @Override
                        public void onConfigureFailed(CameraCaptureSession session) {
                            try {
                                session.close();
                            } catch (Exception ignored) {
                            }
                            dispatchError("session_configure_failed");
                            closeCamera();
                        }
                    },
                    backgroundHandler
            );
        } catch (CameraAccessException e) {
            dispatchError(e.getMessage() != null ? e.getMessage() : "session_failed");
        }
    }

    private void onYuvImageAvailable(ImageReader reader) {
        Image mediaImage = reader.acquireLatestImage();
        if (mediaImage == null) {
            return;
        }
        synchronized (this) {
            long now = SystemClock.elapsedRealtime();
            if (now - lastAnalyzeMs < ANALYZE_INTERVAL_MS) {
                mediaImage.close();
                return;
            }
            if (!started || imageScanner == null) {
                mediaImage.close();
                return;
            }
            lastAnalyzeMs = now;
            ImageScanner scanner = imageScanner;
            try {
                int rotation = computeImageRotationDegrees();
                LuminanceDecode.Frame frame = LuminanceDecode.buildFrame(
                        mediaImage, cropNx, cropNy, cropNw, cropNh, rotation);
                mediaImage.close();
                mediaImage = null;

                net.sourceforge.zbar.Image zimg = new net.sourceforge.zbar.Image(frame.width, frame.height, "Y800");
                try {
                    zimg.setData(frame.data);
                    int n = scanner.scanImage(zimg);
                    if (n != 0) {
                        SymbolSet syms = scanner.getResults();
                        try {
                            for (Symbol sym : syms) {
                                String data = sym.getData();
                                if (data != null && !data.isEmpty()) {
                                    dispatchScan(data);
                                    break;
                                }
                            }
                        } finally {
                            syms.destroy();
                        }
                    }
                } finally {
                    zimg.destroy();
                }
            } catch (Throwable ignored) {
                if (mediaImage != null) {
                    try {
                        mediaImage.close();
                    } catch (Exception ignored2) {
                    }
                }
            }
        }
    }

    private void closeCamera() {
        synchronized (this) {
            cameraOpening = false;
            if (captureSession != null) {
                try {
                    captureSession.close();
                } catch (Exception ignored) {
                }
                captureSession = null;
            }
            releaseImageReader();
            releaseImageScanner();
            if (cameraDevice != null) {
                try {
                    cameraDevice.close();
                } catch (Exception ignored) {
                }
                cameraDevice = null;
            }
        }
    }

    private void startBackgroundThread() {
        if (backgroundThread != null) {
            return;
        }
        backgroundThread = new HandlerThread("BarcodeScannerCamera");
        backgroundThread.start();
        backgroundHandler = new Handler(backgroundThread.getLooper());
    }

    private void stopBackgroundThread() {
        if (backgroundThread == null) {
            return;
        }
        backgroundThread.quitSafely();
        try {
            backgroundThread.join();
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
        }
        backgroundThread = null;
        backgroundHandler = null;
    }
}
