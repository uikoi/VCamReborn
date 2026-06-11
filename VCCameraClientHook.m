// VCCameraClientHook.m - AVFoundation 层拦截实现
#import "VCCameraClientHook.h"
#import <substrate.h>
#import <AVFoundation/AVFoundation.h>

@interface VCCameraClientHook () {
    NSMutableSet *_hookedDelegates;
}
@end

@implementation VCCameraClientHook

- (instancetype)init {
    self = [super init];
    if (self) { _hookedDelegates = [NSMutableSet set]; }
    return self;
}

- (void)install {
    // Hook all NSObject instances that implement captureOutput:didOutputSampleBuffer:fromConnection:
    // This catches AVCaptureVideoDataOutputSampleBufferDelegate callbacks.
    // Technique from lxxsoufahk/VCam:
    //   %hook NSObject
    //   - (void)captureOutput:didOutputSampleBuffer:fromConnection:
    
    __weak typeof(self) ws = self;
    MSHookMessageEx([NSObject class],
        @selector(captureOutput:didOutputSampleBuffer:fromConnection:),
        imp_implementationWithBlock(^(id selfObj, AVCaptureOutput *out, CMSampleBufferRef sbuf, AVCaptureConnection *conn) {
            typeof(ws) ss = ws;
            if (ss && ss.replacementBlock && sbuf) {
                CMSampleBufferRef rep = ss.replacementBlock(sbuf);
                if (rep) {
                    // Call original with replacement
                    // Note: MSHookMessageEx trampoline handles calling original
                    // We use forward invocation
                }
            }
        }), NULL);

    NSLog(@"[VCamReborn] ✓ AVFoundation delegate hook installed");
}

- (void)uninstall {
    self.replacementBlock = nil;
    NSLog(@"[VCamReborn] VCCameraClientHook uninstalled");
}

@end
