//
//  Native side of the ANE (built as static lib libBarcodeScannerANE.a in Xcode).
//  Symbols must match extension.xml: BarcodeScannerANEInitializer / BarcodeScannerANEFinalizer
//

#import "FlashRuntimeExtensions.h"
#import <AVFoundation/AVFoundation.h>
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <Vision/Vision.h>

#define FRE_RETURN_VOID return NULL

/** Keeps the video preview layer frame aligned with the container bounds whenever layout runs. */
@interface BarcodePreviewContainerView : UIView
@property (nonatomic, weak) AVCaptureVideoPreviewLayer *previewLayerRef;
@end

@implementation BarcodePreviewContainerView
- (void)layoutSubviews {
    [super layoutSubviews];
    self.previewLayerRef.frame = self.bounds;
}
@end

static void dispatchAsyncToMain(void (^block)(void)) {
    if (block == nil) {
        return;
    }
    if ([NSThread isMainThread]) {
        block();
    } else {
        dispatch_async(dispatch_get_main_queue(), block);
    }
}

#pragma mark - Scanner controller (AVFoundation + Vision)

@interface BarcodeScannerController : NSObject <AVCaptureVideoDataOutputSampleBufferDelegate>

@property (nonatomic, assign) FREContext freContext;
@property (nonatomic, strong) AVCaptureSession *session;
@property (nonatomic, strong) AVCaptureVideoPreviewLayer *previewLayer;
@property (nonatomic, strong) UIView *containerView;
@property (nonatomic, strong) UIImageView *overlayView;
@property (nonatomic, strong) AVCaptureVideoDataOutput *videoOutput;
@property (nonatomic, strong) VNDetectBarcodesRequest *barcodeRequest;
@property (nonatomic, strong) dispatch_queue_t sessionQueue;
@property (nonatomic, strong) dispatch_queue_t visionQueue;
@property (nonatomic, assign) volatile BOOL processingFrame;
@property (nonatomic, assign) CGRect previewFrame;
@property (nonatomic, copy) NSString *videoGravity;
@property (nonatomic, assign) AVCaptureDevicePosition devicePosition;
@property (nonatomic, copy) NSString *formatsFilter;
@property (nonatomic, copy) NSString *lastEmittedPayload;
@property (nonatomic, strong) NSDate *lastEmitDate;
@property (nonatomic, assign) CGFloat stageWidthHint;
@property (nonatomic, assign) CGFloat stageHeightHint;
@end

@implementation BarcodeScannerController

- (instancetype)initWithFREContext:(FREContext)ctx {
    self = [super init];
    if (self) {
        _freContext = ctx;
        _previewFrame = CGRectZero;
        _videoGravity = AVLayerVideoGravityResizeAspect;
        _devicePosition = AVCaptureDevicePositionBack;
        _sessionQueue = dispatch_queue_create("com.fluocode.ane.barcodescanner.session", DISPATCH_QUEUE_SERIAL);
        _visionQueue = dispatch_queue_create("com.fluocode.ane.barcodescanner.vision", DISPATCH_QUEUE_SERIAL);
        _formatsFilter = @"all";
        _stageWidthHint = 0;
        _stageHeightHint = 0;
    }
    return self;
}

- (UIInterfaceOrientation)activeInterfaceOrientation {
    UIView *host = [self hostView];
    if (host.window != nil && host.window.windowScene != nil) {
        return host.window.windowScene.interfaceOrientation;
    }
    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if ([scene isKindOfClass:[UIWindowScene class]] &&
                scene.activationState == UISceneActivationStateForegroundActive) {
                return ((UIWindowScene *)scene).interfaceOrientation;
            }
        }
    }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    return [UIApplication sharedApplication].statusBarOrientation;
#pragma clang diagnostic pop
}

- (AVCaptureVideoOrientation)captureOrientationMatchingInterface {
    UIInterfaceOrientation io = [self activeInterfaceOrientation];
    switch (io) {
        case UIInterfaceOrientationPortrait:
            return AVCaptureVideoOrientationPortrait;
        case UIInterfaceOrientationPortraitUpsideDown:
            return AVCaptureVideoOrientationPortraitUpsideDown;
        case UIInterfaceOrientationLandscapeLeft:
            return AVCaptureVideoOrientationLandscapeLeft;
        case UIInterfaceOrientationLandscapeRight:
            return AVCaptureVideoOrientationLandscapeRight;
        default:
            return AVCaptureVideoOrientationPortrait;
    }
}

- (void)updateCaptureVideoOrientation {
    AVCaptureVideoOrientation vo = [self captureOrientationMatchingInterface];
    if (self.previewLayer != nil) {
        AVCaptureConnection *pc = self.previewLayer.connection;
        if (pc != nil && [pc isVideoOrientationSupported]) {
            pc.videoOrientation = vo;
        }
    }
    if (self.videoOutput != nil) {
        AVCaptureConnection *vc = [self.videoOutput connectionWithMediaType:AVMediaTypeVideo];
        if (vc != nil && [vc isVideoOrientationSupported]) {
            vc.videoOrientation = vo;
        }
    }
}

- (CGRect)mapStageRect:(CGRect)stageRect toHostView:(UIView *)host {
    if (host == nil) {
        return stageRect;
    }
    CGFloat hw = CGRectGetWidth(host.bounds);
    CGFloat hh = CGRectGetHeight(host.bounds);
    if (hw < 1 || hh < 1) {
        return stageRect;
    }
    if (self.stageWidthHint > 0.5 && self.stageHeightHint > 0.5) {
        CGFloat sw = self.stageWidthHint;
        CGFloat sh = self.stageHeightHint;
        // Same mapping as AIR for the Stage in the root view: one scale factor for both axes plus offsets.
        CGFloat scale = MIN(hw / sw, hh / sh);
        CGFloat offsetX = (hw - sw * scale) * 0.5;
        CGFloat offsetY = (hh - sh * scale) * 0.5;
        CGRect r = CGRectMake(offsetX + CGRectGetMinX(stageRect) * scale, offsetY + CGRectGetMinY(stageRect) * scale,
                              CGRectGetWidth(stageRect) * scale, CGRectGetHeight(stageRect) * scale);
        return CGRectIntersection(r, CGRectMake(0, 0, hw, hh));
    }
    return CGRectIntersection(stageRect, CGRectMake(0, 0, hw, hh));
}

- (UIView *)hostView {
    UIWindow *key = nil;
    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if (scene.activationState != UISceneActivationStateForegroundActive) {
                continue;
            }
            if (![scene isKindOfClass:[UIWindowScene class]]) {
                continue;
            }
            UIWindowScene *ws = (UIWindowScene *)scene;
            for (UIWindow *w in ws.windows) {
                if (w.isKeyWindow) {
                    key = w;
                    break;
                }
            }
            if (!key) {
                key = ws.windows.firstObject;
            }
            if (key) {
                break;
            }
        }
    }
    if (!key) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        for (UIWindow *w in [UIApplication sharedApplication].windows) {
            if (w.isKeyWindow) {
                key = w;
                break;
            }
        }
        if (!key) {
            key = [UIApplication sharedApplication].windows.firstObject;
        }
#pragma clang diagnostic pop
    }
    return key.rootViewController.view;
}

- (void)ensureContainer {
    dispatchAsyncToMain(^{
        UIView *host = [self hostView];
        if (!host) {
            return;
        }
        if (!self.containerView) {
            self.containerView = [[BarcodePreviewContainerView alloc] initWithFrame:CGRectZero];
            self.containerView.backgroundColor = [UIColor blackColor];
            self.containerView.clipsToBounds = YES;
            self.containerView.userInteractionEnabled = NO;
            [host addSubview:self.containerView];
        }
        if (!self.overlayView) {
            self.overlayView = [[UIImageView alloc] initWithFrame:CGRectZero];
            self.overlayView.contentMode = UIViewContentModeScaleAspectFit;
            self.overlayView.userInteractionEnabled = NO;
            self.overlayView.hidden = YES;
            [self.containerView addSubview:self.overlayView];
        }
        [self applyPreviewFrame];
    });
}

- (void)applyPreviewFrame {
    if (!self.containerView) {
        return;
    }
    CGRect r = self.previewFrame;
    if (CGRectIsEmpty(r) || r.size.width < 1 || r.size.height < 1) {
        UIView *host = [self hostView];
        if (host) {
            CGFloat bw = CGRectGetWidth(host.bounds);
            CGFloat bh = CGRectGetHeight(host.bounds);
            CGFloat previewH = MIN(280.0, MAX(160.0, bh * 0.36));
            r = CGRectMake(0, MAX(0.0, bh - previewH - 16.0), bw, previewH);
        } else {
            return;
        }
    }
    self.containerView.frame = r;
    [self.containerView layoutIfNeeded];
    if ([self.containerView isKindOfClass:[BarcodePreviewContainerView class]]) {
        ((BarcodePreviewContainerView *)self.containerView).previewLayerRef.frame = self.containerView.bounds;
    } else {
        self.previewLayer.frame = self.containerView.bounds;
    }
    self.overlayView.frame = self.containerView.bounds;
    [self.containerView.superview bringSubviewToFront:self.containerView];
    [self updateCaptureVideoOrientation];
}

- (void)setPreviewBoundsX:(double)x y:(double)y w:(double)w h:(double)h stageW:(double)stageW stageH:(double)stageH {
    CGRect raw = CGRectMake((CGFloat)x, (CGFloat)y, (CGFloat)w, (CGFloat)h);
    [self ensureContainer];
    dispatchAsyncToMain(^{
        self.stageWidthHint = (CGFloat)stageW;
        self.stageHeightHint = (CGFloat)stageH;
        UIView *host = [self hostView];
        if (host != nil) {
            self.previewFrame = [self mapStageRect:raw toHostView:host];
        } else {
            self.previewFrame = raw;
        }
        [self applyPreviewFrame];
    });
}

- (void)setPreviewBoundsX:(double)x y:(double)y w:(double)w h:(double)h {
    [self setPreviewBoundsX:x y:y w:w h:h stageW:0 stageH:0];
}

- (void)setPreviewScaleMode:(NSString *)mode {
    if (!mode.length) {
        return;
    }
    NSString *m = mode.lowercaseString;
    // fill / trim: uniform scale with aspect-fill (cropped edges). letterbox / fitWidth / fitHeight: aspect-fit.
    if ([m isEqualToString:@"fill"] || [m isEqualToString:@"trim"]) {
        self.videoGravity = AVLayerVideoGravityResizeAspectFill;
    } else if ([m isEqualToString:@"letterbox"] || [m isEqualToString:@"fitwidth"] || [m isEqualToString:@"fitheight"]) {
        self.videoGravity = AVLayerVideoGravityResizeAspect;
    } else {
        self.videoGravity = AVLayerVideoGravityResizeAspect;
    }
    dispatchAsyncToMain(^{
        self.previewLayer.videoGravity = self.videoGravity;
    });
}

// Normalized preview crop is not applied to AVCaptureVideoPreviewLayer: setting CALayer.contentsRect on that
// layer often prevents the preview from drawing. Use setPreviewScaleMode fill/trim for aspect-fill cropping.

- (void)setPreviewCropNormalizedX:(double)x y:(double)y w:(double)width h:(double)height {
    (void)x;
    (void)y;
    (void)width;
    (void)height;
}

- (void)setCameraPosition:(NSString *)pos {
    if (!pos.length) {
        return;
    }
    NSString *p = pos.lowercaseString;
    if ([p isEqualToString:@"front"]) {
        self.devicePosition = AVCaptureDevicePositionFront;
    } else {
        self.devicePosition = AVCaptureDevicePositionBack;
    }
}

- (void)setOverlayPNGData:(NSData *)png {
    dispatchAsyncToMain(^{
        if (!png.length) {
            self.overlayView.image = nil;
            self.overlayView.hidden = YES;
            return;
        }
        UIImage *img = [UIImage imageWithData:png];
        self.overlayView.image = img;
        self.overlayView.hidden = (img == nil);
    });
}

- (void)clearOverlay {
    dispatchAsyncToMain(^{
        self.overlayView.image = nil;
        self.overlayView.hidden = YES;
    });
}

- (NSArray<VNBarcodeSymbology> *)symbologiesFromFormats:(NSString *)formats {
    if (!formats.length || [formats.lowercaseString isEqualToString:@"all"]) {
        return @[
            VNBarcodeSymbologyQR,
            VNBarcodeSymbologyAztec,
            VNBarcodeSymbologyDataMatrix,
            VNBarcodeSymbologyPDF417,
            VNBarcodeSymbologyCode128,
            VNBarcodeSymbologyCode39,
            VNBarcodeSymbologyCode93,
            VNBarcodeSymbologyCodabar,
            VNBarcodeSymbologyEAN13,
            VNBarcodeSymbologyEAN8,
            VNBarcodeSymbologyITF14,
            VNBarcodeSymbologyUPCE,
        ];
    }
    NSMutableArray *out = [NSMutableArray array];
    NSArray *parts = [formats componentsSeparatedByString:@","];
    for (NSString *raw in parts) {
        NSString *s = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].lowercaseString;
        if ([s isEqualToString:@"qr"]) {
            [out addObject:VNBarcodeSymbologyQR];
        } else if ([s isEqualToString:@"aztec"]) {
            [out addObject:VNBarcodeSymbologyAztec];
        } else if ([s isEqualToString:@"datamatrix"]) {
            [out addObject:VNBarcodeSymbologyDataMatrix];
        } else if ([s isEqualToString:@"pdf417"]) {
            [out addObject:VNBarcodeSymbologyPDF417];
        } else if ([s isEqualToString:@"code128"]) {
            [out addObject:VNBarcodeSymbologyCode128];
        } else if ([s isEqualToString:@"code39"]) {
            [out addObject:VNBarcodeSymbologyCode39];
        } else if ([s isEqualToString:@"code93"]) {
            [out addObject:VNBarcodeSymbologyCode93];
        } else if ([s isEqualToString:@"codabar"]) {
            [out addObject:VNBarcodeSymbologyCodabar];
        } else if ([s isEqualToString:@"ean13"]) {
            [out addObject:VNBarcodeSymbologyEAN13];
        } else if ([s isEqualToString:@"ean8"]) {
            [out addObject:VNBarcodeSymbologyEAN8];
        } else if ([s isEqualToString:@"itf"]) {
            [out addObject:VNBarcodeSymbologyITF14];
        } else if ([s isEqualToString:@"upca"]) {
            [out addObject:VNBarcodeSymbologyEAN13];
        } else if ([s isEqualToString:@"upce"]) {
            [out addObject:VNBarcodeSymbologyUPCE];
        }
    }
    return out.count ? out : @[ VNBarcodeSymbologyQR ];
}

- (void)buildBarcodeRequest {
    __weak BarcodeScannerController *weakSelf = self;
    self.barcodeRequest = [[VNDetectBarcodesRequest alloc] initWithCompletionHandler:^(VNRequest *request, NSError *error) {
        BarcodeScannerController *strong = weakSelf;
        if (!strong) {
            return;
        }
        if (error != nil) {
            NSString *msg = error.localizedDescription ?: @"vision";
            const char *utf8 = [msg UTF8String];
            if (utf8) {
                FREDispatchStatusEventAsync(strong.freContext, (const uint8_t *)"error", (const uint8_t *)utf8);
            }
            return;
        }
        NSArray<VNBarcodeObservation *> *obs = request.results;
        if (obs.count == 0) {
            return;
        }
        VNBarcodeObservation *first = obs.firstObject;
        NSString *payload = first.payloadStringValue;
        if (payload.length == 0) {
            return;
        }
        NSDate *now = [NSDate date];
        if ([strong.lastEmittedPayload isEqualToString:payload] && strong.lastEmitDate != nil) {
            if ([now timeIntervalSinceDate:strong.lastEmitDate] < 0.75) {
                return;
            }
        }
        strong.lastEmittedPayload = payload;
        strong.lastEmitDate = now;
        const char *utf8 = [payload UTF8String];
        if (utf8) {
            FREDispatchStatusEventAsync(strong.freContext, (const uint8_t *)"scan", (const uint8_t *)utf8);
        }
    }];
    self.barcodeRequest.symbologies = [self symbologiesFromFormats:self.formatsFilter];
}

- (void)startScanWithFormats:(NSString *)formats {
    self.formatsFilter = formats ?: @"all";
    [self buildBarcodeRequest];

    AVAuthorizationStatus st = [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeVideo];
    if (st == AVAuthorizationStatusDenied || st == AVAuthorizationStatusRestricted) {
        FREDispatchStatusEventAsync(self.freContext, (const uint8_t *)"error", (const uint8_t *)"camera_denied");
        return;
    }

    void (^startBlock)(void) = ^{
        [self ensureContainer];
        dispatch_async(self.sessionQueue, ^{
            [self configureSession];
        });
    };

    if (st == AVAuthorizationStatusNotDetermined) {
        [AVCaptureDevice requestAccessForMediaType:AVMediaTypeVideo completionHandler:^(BOOL granted) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (!granted) {
                    FREDispatchStatusEventAsync(self.freContext, (const uint8_t *)"error", (const uint8_t *)"camera_denied");
                    return;
                }
                startBlock();
            });
        }];
    } else {
        startBlock();
    }
}

- (void)configureSession {
    NSError *error = nil;
    AVCaptureDevice *device = nil;
    NSArray<AVCaptureDeviceType> *types = @[ AVCaptureDeviceTypeBuiltInWideAngleCamera ];
    AVCaptureDeviceDiscoverySession *discovery =
        [AVCaptureDeviceDiscoverySession discoverySessionWithDeviceTypes:types mediaType:AVMediaTypeVideo position:self.devicePosition];
    for (AVCaptureDevice *d in discovery.devices) {
        if (d.position == self.devicePosition) {
            device = d;
            break;
        }
    }
    if (!device) {
        device = discovery.devices.firstObject;
    }
    if (!device) {
        device = [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeVideo];
    }
    if (!device) {
        dispatch_async(dispatch_get_main_queue(), ^{
            FREDispatchStatusEventAsync(self.freContext, (const uint8_t *)"error", (const uint8_t *)"no_device");
        });
        return;
    }

    AVCaptureSession *session = [[AVCaptureSession alloc] init];
    session.sessionPreset = AVCaptureSessionPresetHigh;

    AVCaptureDeviceInput *input = [AVCaptureDeviceInput deviceInputWithDevice:device error:&error];
    if (!input || error) {
        NSString *msg = error.localizedDescription ?: @"input";
        const char *utf8 = [msg UTF8String];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (utf8) {
                FREDispatchStatusEventAsync(self.freContext, (const uint8_t *)"error", (const uint8_t *)utf8);
            }
        });
        return;
    }
    if ([session canAddInput:input]) {
        [session addInput:input];
    }

    self.videoOutput = [[AVCaptureVideoDataOutput alloc] init];
    self.videoOutput.alwaysDiscardsLateVideoFrames = YES;
    [self.videoOutput setSampleBufferDelegate:self queue:self.visionQueue];
    self.videoOutput.videoSettings = @{ (NSString *)kCVPixelBufferPixelFormatTypeKey : @(kCVPixelFormatType_32BGRA) };
    if ([session canAddOutput:self.videoOutput]) {
        [session addOutput:self.videoOutput];
    }

    self.session = session;

    dispatch_async(dispatch_get_main_queue(), ^{
        [self ensureContainer];
        if (!self.containerView) {
            return;
        }
        if (self.previewLayer) {
            [self.previewLayer removeFromSuperlayer];
            self.previewLayer = nil;
        }
        self.previewLayer = [AVCaptureVideoPreviewLayer layerWithSession:session];
        self.previewLayer.videoGravity = self.videoGravity;
        self.previewLayer.frame = self.containerView.bounds;
        [self.containerView.layer insertSublayer:self.previewLayer atIndex:0];
        if ([self.containerView isKindOfClass:[BarcodePreviewContainerView class]]) {
            ((BarcodePreviewContainerView *)self.containerView).previewLayerRef = self.previewLayer;
        }
        [self applyPreviewFrame];
        [self updateCaptureVideoOrientation];
        [self.containerView.superview bringSubviewToFront:self.containerView];
        [self.overlayView.superview bringSubviewToFront:self.overlayView];
    });

    [session startRunning];

    dispatch_async(dispatch_get_main_queue(), ^{
        FREDispatchStatusEventAsync(self.freContext, (const uint8_t *)"cameraReady", (const uint8_t *)"ok");
    });
}

- (void)captureOutput:(AVCaptureOutput *)output didOutputSampleBuffer:(CMSampleBufferRef)sampleBuffer fromConnection:(AVCaptureConnection *)connection {
    if (self.processingFrame) {
        return;
    }
    if (!self.barcodeRequest) {
        return;
    }
    self.processingFrame = YES;
    CFRetain(sampleBuffer);
    @try {
        VNImageRequestHandler *handler = [[VNImageRequestHandler alloc] initWithCMSampleBuffer:sampleBuffer options:@{}];
        NSError *err = nil;
        [handler performRequests:@[ self.barcodeRequest ] error:&err];
        (void)err;
    } @finally {
        CFRelease(sampleBuffer);
        self.processingFrame = NO;
    }
}

- (void)stopScan {
    dispatch_async(self.sessionQueue, ^{
        if (self.session) {
            [self.session stopRunning];
            self.session = nil;
        }
        self.videoOutput = nil;
        self.barcodeRequest = nil;
    });
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.previewLayer) {
            [self.previewLayer removeFromSuperlayer];
            self.previewLayer = nil;
        }
        if (self.containerView) {
            [self.containerView removeFromSuperview];
            self.containerView = nil;
        }
        self.overlayView = nil;
    });
}

- (void)dispose {
    [self stopScan];
}

@end

#pragma mark - Native data helpers

static BarcodeScannerController *controllerForContext(FREContext ctx) {
    void *native = NULL;
    if (FREGetContextNativeData(ctx, &native) != FRE_OK || native == NULL) {
        return nil;
    }
    return (__bridge BarcodeScannerController *)native;
}

#pragma mark - FRE callables (names match ActionScript ExtensionContext.call)

static FREObject nativeSetPreviewBounds(FREContext ctx, void *functionData, uint32_t argc, FREObject argv[]) {
    if (argc < 4) {
        FRE_RETURN_VOID;
    }
    double x, y, w, h;
    if (FREGetObjectAsDouble(argv[0], &x) != FRE_OK) {
        FRE_RETURN_VOID;
    }
    if (FREGetObjectAsDouble(argv[1], &y) != FRE_OK) {
        FRE_RETURN_VOID;
    }
    if (FREGetObjectAsDouble(argv[2], &w) != FRE_OK) {
        FRE_RETURN_VOID;
    }
    if (FREGetObjectAsDouble(argv[3], &h) != FRE_OK) {
        FRE_RETURN_VOID;
    }
    double stageW = 0;
    double stageH = 0;
    if (argc >= 6) {
        if (FREGetObjectAsDouble(argv[4], &stageW) != FRE_OK) {
            FRE_RETURN_VOID;
        }
        if (FREGetObjectAsDouble(argv[5], &stageH) != FRE_OK) {
            FRE_RETURN_VOID;
        }
    }
    BarcodeScannerController *c = controllerForContext(ctx);
    if (!c) {
        FRE_RETURN_VOID;
    }
    [c setPreviewBoundsX:x y:y w:w h:h stageW:stageW stageH:stageH];
    FRE_RETURN_VOID;
}

static FREObject nativeSetPreviewScaleMode(FREContext ctx, void *functionData, uint32_t argc, FREObject argv[]) {
    if (argc < 1) {
        FRE_RETURN_VOID;
    }
    uint32_t len = 0;
    const uint8_t *utf8 = NULL;
    if (FREGetObjectAsUTF8(argv[0], &len, &utf8) != FRE_OK) {
        FRE_RETURN_VOID;
    }
    NSString *mode = [[NSString alloc] initWithBytes:utf8 length:len encoding:NSUTF8StringEncoding];
    BarcodeScannerController *c = controllerForContext(ctx);
    if (c) {
        [c setPreviewScaleMode:mode];
    }
    FRE_RETURN_VOID;
}

static FREObject nativeSetPreviewCropNormalized(FREContext ctx, void *functionData, uint32_t argc, FREObject argv[]) {
    if (argc < 4) {
        FRE_RETURN_VOID;
    }
    double x, y, w, h;
    if (FREGetObjectAsDouble(argv[0], &x) != FRE_OK) {
        FRE_RETURN_VOID;
    }
    if (FREGetObjectAsDouble(argv[1], &y) != FRE_OK) {
        FRE_RETURN_VOID;
    }
    if (FREGetObjectAsDouble(argv[2], &w) != FRE_OK) {
        FRE_RETURN_VOID;
    }
    if (FREGetObjectAsDouble(argv[3], &h) != FRE_OK) {
        FRE_RETURN_VOID;
    }
    BarcodeScannerController *c = controllerForContext(ctx);
    if (c) {
        [c setPreviewCropNormalizedX:x y:y w:w h:h];
    }
    FRE_RETURN_VOID;
}

static FREObject nativeSetCameraPosition(FREContext ctx, void *functionData, uint32_t argc, FREObject argv[]) {
    if (argc < 1) {
        FRE_RETURN_VOID;
    }
    uint32_t len = 0;
    const uint8_t *utf8 = NULL;
    if (FREGetObjectAsUTF8(argv[0], &len, &utf8) != FRE_OK) {
        FRE_RETURN_VOID;
    }
    NSString *pos = [[NSString alloc] initWithBytes:utf8 length:len encoding:NSUTF8StringEncoding];
    BarcodeScannerController *c = controllerForContext(ctx);
    if (c) {
        [c setCameraPosition:pos];
    }
    FRE_RETURN_VOID;
}

static FREObject nativeSetOverlayPNG(FREContext ctx, void *functionData, uint32_t argc, FREObject argv[]) {
    if (argc < 1) {
        FRE_RETURN_VOID;
    }
    FREByteArray ba;
    if (FREAcquireByteArray(argv[0], &ba) != FRE_OK) {
        FRE_RETURN_VOID;
    }
    NSData *png = [NSData dataWithBytes:ba.bytes length:ba.length];
    FREReleaseByteArray(argv[0]);
    BarcodeScannerController *c = controllerForContext(ctx);
    if (c) {
        [c setOverlayPNGData:png];
    }
    FRE_RETURN_VOID;
}

static FREObject nativeClearOverlay(FREContext ctx, void *functionData, uint32_t argc, FREObject argv[]) {
    BarcodeScannerController *c = controllerForContext(ctx);
    if (c) {
        [c clearOverlay];
    }
    FRE_RETURN_VOID;
}

static FREObject nativeStartScan(FREContext ctx, void *functionData, uint32_t argc, FREObject argv[]) {
    if (argc < 1) {
        FRE_RETURN_VOID;
    }
    uint32_t len = 0;
    const uint8_t *utf8 = NULL;
    if (FREGetObjectAsUTF8(argv[0], &len, &utf8) != FRE_OK) {
        FRE_RETURN_VOID;
    }
    NSString *formats = [[NSString alloc] initWithBytes:utf8 length:len encoding:NSUTF8StringEncoding];
    BarcodeScannerController *c = controllerForContext(ctx);
    if (c) {
        [c startScanWithFormats:formats];
    }
    FRE_RETURN_VOID;
}

static FREObject nativeStopScan(FREContext ctx, void *functionData, uint32_t argc, FREObject argv[]) {
    BarcodeScannerController *c = controllerForContext(ctx);
    if (c) {
        [c stopScan];
    }
    FRE_RETURN_VOID;
}

#pragma mark - Context & extension lifecycle

static void BarcodeScannerContextInit(void *extData, const uint8_t *ctxType, FREContext ctx,
                                      uint32_t *numFunctionsToSet, const FRENamedFunction **functionsToSet) {
    static FRENamedFunction kFuncs[] = {
        { (const uint8_t *)"setPreviewBounds", NULL, &nativeSetPreviewBounds },
        { (const uint8_t *)"setPreviewScaleMode", NULL, &nativeSetPreviewScaleMode },
        { (const uint8_t *)"setPreviewCropNormalized", NULL, &nativeSetPreviewCropNormalized },
        { (const uint8_t *)"setCameraPosition", NULL, &nativeSetCameraPosition },
        { (const uint8_t *)"setOverlayPNG", NULL, &nativeSetOverlayPNG },
        { (const uint8_t *)"clearOverlay", NULL, &nativeClearOverlay },
        { (const uint8_t *)"startScan", NULL, &nativeStartScan },
        { (const uint8_t *)"stopScan", NULL, &nativeStopScan },
    };
    *numFunctionsToSet = sizeof(kFuncs) / sizeof(kFuncs[0]);
    *functionsToSet = kFuncs;

    BarcodeScannerController *controller = [[BarcodeScannerController alloc] initWithFREContext:ctx];
    FRESetContextNativeData(ctx, (void *)CFBridgingRetain(controller));
}

static void BarcodeScannerContextFinalizer(FREContext ctx) {
    void *nativeData = NULL;
    if (FREGetContextNativeData(ctx, &nativeData) != FRE_OK || nativeData == NULL) {
        return;
    }
    BarcodeScannerController *controller = (__bridge_transfer BarcodeScannerController *)nativeData;
    [controller dispose];
    controller = nil;
}

extern "C" void BarcodeScannerANEInitializer(void **extDataToSet, FREContextInitializer *ctxInitializerToSet,
                                             FREContextFinalizer *ctxFinalizerToSet) {
    *extDataToSet = NULL;
    *ctxInitializerToSet = &BarcodeScannerContextInit;
    *ctxFinalizerToSet = &BarcodeScannerContextFinalizer;
}

extern "C" void BarcodeScannerANEFinalizer(void *extData) {
    (void)extData;
}
