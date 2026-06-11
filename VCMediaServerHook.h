// VCMediaServerHook.h - 系统底层 mediaserverd BWNodeOutput Hook
// 参考: vcam-ios (EthanArbuckle) + vcam本地视频底层版.deb 逆向
// 核心: 在 mediaserverd 中 hook BWNodeOutput::emitSampleBuffer
//       使用原地像素覆写 (in-place pixel overwrite) 替换整个系统相机帧

#import <Foundation/Foundation.h>
#import <CoreMedia/CoreMedia.h>
#import <CoreVideo/CoreVideo.h>

NS_ASSUME_NONNULL_BEGIN

/// 帧替换回调: 返回 YES 表示已替换, NO 表示跳过
typedef BOOL (^VCMediaReplacementBlock)(CMSampleBufferRef sampleBuffer);

@interface VCMediaServerHook : NSObject

/// 帧替换 block
@property (nonatomic, copy, nullable) VCMediaReplacementBlock replacementBlock;

/// 是否已启用
@property (nonatomic, readonly) BOOL isEnabled;

/// 安装 Hook (必须在 mediaserverd 进程中调用)
- (void)install;

/// 卸载 Hook
- (void)uninstall;

/// 启用/禁用替换
- (void)setEnabled:(BOOL)enabled;

@end

NS_ASSUME_NONNULL_END
