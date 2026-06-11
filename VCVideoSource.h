// VCVideoSource.h - 视频/图像源管理器
// 参考: lxxsoufahk/VCam MediaManager + vcam-ios image_utils
// 支持: 视频文件 (AVAssetReader)、静态图片 (CIImage)、RTMP 直播流

#import <Foundation/Foundation.h>
#import <CoreVideo/CoreVideo.h>

typedef NS_ENUM(NSInteger, VCVideoSourceType) {
    VCVideoSourceTypeNone,
    VCVideoSourceTypeVideo,    // 本地视频
    VCVideoSourceTypeImage,    // 静态图片
    VCVideoSourceTypeRTMP,     // RTMP 直播流
};

@class AVAssetReader, AVAssetReaderTrackOutput;

@interface VCVideoSource : NSObject

@property (nonatomic, readonly) VCVideoSourceType currentType;
@property (nonatomic, readonly) CGSize videoSize;
@property (nonatomic,   assign) BOOL loopPlayback;
@property (nonatomic, readonly) BOOL isRunning;

- (void)loadSource:(VCVideoSourceType)type path:(NSString *)path;
- (void)start;
- (void)stop;
- (CVPixelBufferRef)copyCurrentFrame;  // caller must CVPixelBufferRelease

@end
