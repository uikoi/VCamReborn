// VCCameraHook.h - AVFoundation 层相机 Hook
// 参考: iOS虚拟摄像头 CSDN + vcam125-bypass 方式
// 拦截 AVCaptureVideoDataOutput 的 sample buffer delegate

#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>

NS_ASSUME_NONNULL_BEGIN

typedef CMSampleBufferRef _Nullable (^VCFrameReplacementBlock)(CMSampleBufferRef original);

@interface VCCameraHook : NSObject

/// 帧替换回调: 返回替换帧 (返回 nil 则不变)
@property (nonatomic, copy, nullable) VCFrameReplacementBlock replacementProvider;

- (void)install;
- (void)uninstall;
- (void)registerOutput:(AVCaptureVideoDataOutput *)output
              delegate:(id)delegate
                 queue:(dispatch_queue_t)queue;

@end

// 拦截器: 实现 AVCaptureVideoDataOutputSampleBufferDelegate
// 在 captureOutput:didOutputSampleBuffer:fromConnection: 中注入替换逻辑
@interface VCCameraInterceptor : NSObject <AVCaptureVideoDataOutputSampleBufferDelegate>
@property (nonatomic, weak) id<AVCaptureVideoDataOutputSampleBufferDelegate> realDelegate;
@property (nonatomic, copy) VCFrameReplacementBlock replacementProvider;
@end

NS_ASSUME_NONNULL_END
