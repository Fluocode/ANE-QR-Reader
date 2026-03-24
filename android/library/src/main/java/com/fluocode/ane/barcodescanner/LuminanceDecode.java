package com.fluocode.ane.barcodescanner;

import android.media.Image;

import java.nio.ByteBuffer;

/**
 * Converts YUV_420_888 ({@link android.graphics.ImageFormat#YUV_420_888}) camera frames to dense grayscale
 * for ZBar: copies the Y plane,
 * applies an optional normalized crop, then rotates pixels to match device orientation.
 */
final class LuminanceDecode {

    static final class Frame {
        final byte[] data;
        final int width;
        final int height;

        Frame(byte[] data, int width, int height) {
            this.data = data;
            this.width = width;
            this.height = height;
        }
    }

    private LuminanceDecode() {
    }

    static Frame buildFrame(Image image, double cropNx, double cropNy, double cropNw, double cropNh, int rotationDeg) {
        int iw = image.getWidth();
        int ih = image.getHeight();
        byte[] full = extractYPlaneDense(image);
        int cx = clamp((int) Math.round(cropNx * iw), 0, Math.max(0, iw - 1));
        int cy = clamp((int) Math.round(cropNy * ih), 0, Math.max(0, ih - 1));
        int cw = clamp((int) Math.round(cropNw * iw), 1, Math.max(1, iw - cx));
        int ch = clamp((int) Math.round(cropNh * ih), 1, Math.max(1, ih - cy));
        byte[] cropped = cropRect(full, iw, ih, cx, cy, cw, ch);
        return orient(cropped, cw, ch, rotationDeg);
    }

    private static int clamp(int v, int min, int max) {
        if (v < min) {
            return min;
        }
        if (v > max) {
            return max;
        }
        return v;
    }

    static byte[] extractYPlaneDense(Image image) {
        int width = image.getWidth();
        int height = image.getHeight();
        Image.Plane plane = image.getPlanes()[0];
        ByteBuffer buf = plane.getBuffer();
        int rowStride = plane.getRowStride();
        int pixelStride = plane.getPixelStride();
        byte[] out = new byte[width * height];
        if (pixelStride == 1 && rowStride == width) {
            buf.get(out);
            return out;
        }
        int offset = 0;
        for (int row = 0; row < height; row++) {
            int rowStart = row * rowStride;
            for (int col = 0; col < width; col++) {
                out[offset++] = buf.get(rowStart + col * pixelStride);
            }
        }
        return out;
    }

    private static byte[] cropRect(byte[] src, int srcW, int srcH, int left, int top, int cw, int ch) {
        if (left == 0 && top == 0 && cw == srcW && ch == srcH) {
            return src;
        }
        byte[] out = new byte[cw * ch];
        for (int row = 0; row < ch; row++) {
            System.arraycopy(src, (top + row) * srcW + left, out, row * cw, cw);
        }
        return out;
    }

    private static Frame orient(byte[] data, int w, int h, int rotationDeg) {
        int r = ((rotationDeg % 360) + 360) % 360;
        switch (r) {
            case 0:
                return new Frame(data, w, h);
            case 90:
                return new Frame(rotate90Clockwise(data, w, h), h, w);
            case 180:
                return new Frame(rotate180(data, w, h), w, h);
            case 270:
                return new Frame(rotate270Clockwise(data, w, h), h, w);
            default:
                return new Frame(data, w, h);
        }
    }

    private static byte[] rotate90Clockwise(byte[] in, int w, int h) {
        byte[] out = new byte[w * h];
        for (int y = 0; y < h; y++) {
            for (int x = 0; x < w; x++) {
                int nx = h - 1 - y;
                int ny = x;
                out[ny * h + nx] = in[y * w + x];
            }
        }
        return out;
    }

    private static byte[] rotate270Clockwise(byte[] in, int w, int h) {
        byte[] out = new byte[w * h];
        for (int y = 0; y < h; y++) {
            for (int x = 0; x < w; x++) {
                int nx = y;
                int ny = w - 1 - x;
                out[ny * h + nx] = in[y * w + x];
            }
        }
        return out;
    }

    private static byte[] rotate180(byte[] in, int w, int h) {
        byte[] out = new byte[w * h];
        for (int y = 0; y < h; y++) {
            for (int x = 0; x < w; x++) {
                out[(h - 1 - y) * w + (w - 1 - x)] = in[y * w + x];
            }
        }
        return out;
    }
}
