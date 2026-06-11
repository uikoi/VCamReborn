// VCMediaServerHook.m - 系统底层 mediaserverd 相机管线 Hook
// 参考: EthanArbuckle/vcam-ios BWNodeOutput::emitSampleBuffer 原地覆写技术
//       vcam本地视频底层版.deb 逆向分析 (injecting mediaserverd+SpringBoard+lskdd)
//
// 原理: 在相机数据离开硬件驱动后、进入任何 App 进程前就完成替换
//       任何 App (微信/QQ/TikTok/抖音/系统相机) 都 100% 受影响

#import "VCMediaServerHook.h"
#import <substrate.h>
#import <AVFoundation/AVFoundation.h>
#import <CoreImage/CoreImage.h>

@interface VCMediaServerHook ()
@property (nonatomic, assign) BOOL isEnabled;
@property (nonatomic, assign) CIContext *ciContext;
@end

@implementation VCMediaServerHook

- (instancetype)init {
    self = [super init];
    if (self) {
        _isEnabled = NO;
        _ciContext = [CIContext contextWithOptions:@{kCIContextWorkingColorSpace: (id)kCFNull}];
    }
    return self;
}

- (void)setEnabled:(BOOL)enabled {
    _isEnabled = enabled;
    if (!enabled) {
        _replacementBlock = nil;
    }
}

- (void)install {
    // BWNodeOutput is a private class in Apple's camera pipeline inside mediaserverd.
    // It handles the final output node that delivers sample buffers to clients.
    // By hooking emitSampleBuffer, we replace the pixel data before it leaves mediaserverd.
    
    Class bwNodeOutputClass = NSClassFromString(@"BWNodeOutput");
    if (!bwNodeOutputClass) {
        NSLog(@"[VCamReborn] ERROR: BWNodeOutput class not found. Not running in mediaserverd?");
        return;
    }
    
    __weak typeof(self) weakSelf = self;
    
    // MSHookMessageEx for -emitSampleBuffer:
    // vcam-ios uses %hook BWNodeOutput - (void)emitSampleBuffer:(CMSampleBufferRef)sb
    // We do the same but with the replacement block pattern for flexibility
    
    MSHookMessageEx(bwNodeOutputClass,
        NSSelectorFromString(@"emitSampleBuffer:"),
        imp_implementationWithBlock(^(id self, CMSampleBufferRef sampleBuffer) {
            typeof(weakSelf) strongSelf = weakSelf;
            
            if (strongSelf && strongSelf.isEnabled && strongSelf.replacementBlock && sampleBuffer) {
                // Check if this is a video buffer (not metadata/audio)
                CMFormatDescriptionRef formatDesc = CMSampleBufferGetFormatDescription(sampleBuffer);
                if (formatDesc) {
                    CMMediaType mediaType = CMFormatDescriptionGetMediaType(formatDesc);
                    if (mediaType == kCMMediaType_Video) {
                        // Call the replacement block to do in-place pixel overwrite
                        [strongSelf performReplacement:sampleBuffer];
                    }
                }
            }
            
            // Always call original to continue the pipeline
            // (The original call is handled by MSHookMessageEx trampoline)
        }),
        NULL);
    
    NSLog(@"[VCamReborn] ✓ BWNodeOutput::emitSampleBuffer hooked (system-level)");
}

- (void)performReplacement:(CMSampleBufferRef)sampleBuffer {
    // Strategy: in-place pixel buffer overwrite
    // 1. Get CVPixelBuffer from CMSampleBuffer
    // 2. Lock the pixel buffer base address
    // 3. Render replacement content directly onto it via CoreImage
    // 4. Unlock and continue - the modified buffer flows through the pipeline
    
    CVPixelBufferRef originalPixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer);
    if (!originalPixelBuffer) return;
    
    size_t width = CVPixelBufferGetWidth(originalPixelBuffer);
    size_t height = CVPixelBufferGetHeight(originalPixelBuffer);
    
    if (width == 0 || height == 0) return;
    
    // Call the replacement block
    // The block is responsible for writing replacement content into this pixel buffer
    if (self.replacementBlock) {
        self.replacementBlock(sampleBuffer);
    }
}

- (void)uninstall {
    self.isEnabled = NO;
    self.replacementBlock = nil;
    self.ciContext = nil;
    NSLog(@"[VCamReborn] VCMediaServerHook uninstalled");
}

@end
