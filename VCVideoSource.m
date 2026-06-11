// VCVideoSource.m - 视频/图像源管理器实现
// 整合了 lxxsoufahk/VCam 的 AVAssetReader + vcam-ios 的图像加载技术

#import "VCVideoSource.h"
#import <AVFoundation/AVFoundation.h>
#import <CoreImage/CoreImage.h>
#import <UIKit/UIKit.h>
#import <ImageIO/ImageIO.h>

@interface VCVideoSource ()
@property (nonatomic, assign) VCVideoSourceType currentType;
@property (nonatomic, assign) CGSize videoSize;
@property (nonatomic, assign) BOOL isRunning;
@property (nonatomic, strong) AVAssetReader *videoReader;
@property (nonatomic, strong) AVAssetReaderTrackOutput *videoOutput;
@property (nonatomic, strong) AVAsset *currentAsset;
@property (nonatomic, assign) CVPixelBufferRef staticImageBuffer;
@property (nonatomic, strong) dispatch_queue_t readQueue;
@end

@implementation VCVideoSource

- (instancetype)init {
    self = [super init];
    if (self) {
        _currentType = VCVideoSourceTypeNone;
        _videoSize = CGSizeMake(1920, 1080);
        _loopPlayback = YES;
        _isRunning = NO;
        _readQueue = dispatch_queue_create("com.vcam.reborn.source", DISPATCH_QUEUE_SERIAL);
    }
    return self;
}

- (void)dealloc {
    [self stop];
    if (_staticImageBuffer) { CVPixelBufferRelease(_staticImageBuffer); _staticImageBuffer = NULL; }
}

- (void)loadSource:(VCVideoSourceType)type path:(NSString *)path {
    dispatch_async(_readQueue, ^{
        [self cleanupCurrentSource];
        self.currentType = type;
        
        switch (type) {
            case VCVideoSourceTypeVideo:
                [self loadVideo:path];
                break;
            case VCVideoSourceTypeImage:
                [self loadImage:path];
                break;
            case VCVideoSourceTypeRTMP:
                [self connectRTMP:path];
                break;
            default:
                break;
        }
    });
}

#pragma mark - Video Loading (AVAssetReader approach from lxxsoufahk/VCam)

- (void)loadVideo:(NSString *)path {
    AVAsset *asset = [AVAsset assetWithURL:[NSURL fileURLWithPath:path]];
    if (!asset) return;
    
    NSArray *videoTracks = [asset tracksWithMediaType:AVMediaTypeVideo];
    if (videoTracks.count == 0) return;
    
    AVAssetTrack *track = videoTracks.firstObject;
    CGSize size = track.naturalSize;
    CGAffineTransform t = track.preferredTransform;
    size = CGSizeApplyAffineTransform(size, t);
    size.width = fabs(size.width);
    size.height = fabs(size.height);
    if (size.width > 0 && size.height > 0) {
        self.videoSize = size;
    }
    
    self.currentAsset = asset;
    [self setupVideoReader];
    NSLog(@"[VCamReborn] Video loaded: %@ (%.0fx%.0f)", [path lastPathComponent], size.width, size.height);
}

- (void)setupVideoReader {
    if (!_currentAsset) return;
    NSError *err = nil;
    _videoReader = [AVAssetReader assetReaderWithAsset:_currentAsset error:&err];
    if (err) return;
    
    NSArray *tracks = [_currentAsset tracksWithMediaType:AVMediaTypeVideo];
    if (tracks.count == 0) return;
    
    NSDictionary *settings = @{
        (NSString *)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_420YpCbCr8BiPlanarFullRange)
    };
    _videoOutput = [AVAssetReaderTrackOutput assetReaderTrackOutputWithTrack:tracks.firstObject
                                                               outputSettings:settings];
    _videoOutput.alwaysCopiesSampleData = NO;
    [_videoReader addOutput:_videoOutput];
    [_videoReader startReading];
}

#pragma mark - Image Loading (vcam-ios approach with CIImage)

- (void)loadImage:(NSString *)path {
    CGImageSourceRef src = CGImageSourceCreateWithURL((CFURLRef)[NSURL fileURLWithPath:path], NULL);
    if (!src) return;
    CGImageRef cgImg = CGImageSourceCreateImageAtIndex(src, 0, NULL);
    CFRelease(src);
    if (!cgImg) return;
    
    size_t w = CGImageGetWidth(cgImg), h = CGImageGetHeight(cgImg);
    NSDictionary *attrs = @{(id)kCVPixelBufferIOSurfacePropertiesKey: @{}};
    CVPixelBufferRef buf = NULL;
    CVPixelBufferCreate(kCFAllocatorDefault, w, h, kCVPixelFormatType_32BGRA, (CFDictionaryRef)attrs, &buf);
    
    if (buf) {
        CIImage *ciImg = [CIImage imageWithCGImage:cgImg];
        CIContext *ctx = [CIContext context];
        [ctx render:ciImg toCVPixelBuffer:buf];
        
        if (_staticImageBuffer) CVPixelBufferRelease(_staticImageBuffer);
        _staticImageBuffer = buf;
        _videoSize = CGSizeMake(w, h);
        NSLog(@"[VCamReborn] Image loaded: %@ (%zux%zu)", [path lastPathComponent], w, h);
    }
    CGImageRelease(cgImg);
}

- (void)connectRTMP:(NSString *)url {
    // RTMP 拉流功能 - 需要 librtmp 支持
    // 作为扩展保留接口
    NSLog(@"[VCamReborn] RTMP not implemented yet: %@", url);
}

#pragma mark - Frame Retrieval

- (CVPixelBufferRef)copyCurrentFrame {
    if (!_isRunning) return NULL;
    
    switch (_currentType) {
        case VCVideoSourceTypeVideo:
            return [self nextVideoFrame];
        case VCVideoSourceTypeImage:
            return _staticImageBuffer ? CVPixelBufferRetain(_staticImageBuffer), _staticImageBuffer : NULL;
        case VCVideoSourceTypeNone:
        default:
            return NULL;
    }
}

- (CVPixelBufferRef)nextVideoFrame {
    if (!_videoOutput) return NULL;
    
    CMSampleBufferRef sb = [_videoOutput copyNextSampleBuffer];
    if (!sb) {
        if (_loopPlayback) {
            [self setupVideoReader];
            sb = [_videoOutput copyNextSampleBuffer];
        }
        if (!sb) return NULL;
    }
    
    CVPixelBufferRef pb = CMSampleBufferGetImageBuffer(sb);
    if (pb) CVPixelBufferRetain(pb);
    CFRelease(sb);
    return pb;
}

- (void)cleanupCurrentSource {
    if (_staticImageBuffer) { CVPixelBufferRelease(_staticImageBuffer); _staticImageBuffer = NULL; }
    _videoReader = nil;
    _videoOutput = nil;
    _currentAsset = nil;
}

- (void)start { _isRunning = YES; }
- (void)stop  { _isRunning = NO; [self cleanupCurrentSource]; _currentType = VCVideoSourceTypeNone; }

@end
