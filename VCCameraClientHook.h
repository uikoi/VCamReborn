// VCCameraClientHook.h - AVFoundation 客户端 Hook (SpringBoard 层兜底)
// 参考: lxxsoufahk/VCam (Tweak.xm) NSObject captureOutput delegate 拦截
// 作用: 当 mediaserverd 层因某种原因未能替换时, 应用层兜底替换

#import <Foundation/Foundation.h>
#import <CoreMedia/CoreMedia.h>

NS_ASSUME_NONNULL_BEGIN

typedef CMSampleBufferRef _Nullable (^VCFrameReplacementBlock)(CMSampleBufferRef original);

@interface VCCameraClientHook : NSObject
@property (nonatomic, copy, nullable) VCFrameReplacementBlock replacementBlock;
- (void)install;
- (void)uninstall;
@end

NS_ASSUME_NONNULL_END
