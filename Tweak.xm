// Tweak.xm - VCamReborn 主入口 (Logos语法)
// 新增: VCVideoEnhancer 集成 — 屏幕取色打色 + 自动画面纠正

#import <substrate.h>
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <CoreMedia/CoreMedia.h>
#import "VCMediaServerHook.h"
#import "VCCameraClientHook.h"
#import "VCVideoSource.h"
#import "VCFrameBuffer.h"
#import "VCSettingsManager.h"
#import "VCFloatingBall.h"
#import "VCNotifyRelay.h"
#import "VCVideoEnhancer.h"   // ★ 新增

// ═══ 全局单例 ═══
static VCSettingsManager  *g_settings = nil;
static VCVideoSource      *g_videoSource = nil;
static VCFrameBuffer      *g_frameBuffer = nil;
static VCMediaServerHook  *g_mediaHook = nil;
static VCCameraClientHook *g_clientHook = nil;
static VCFloatingBall     *g_floatingBall = nil;
static VCNotifyRelay      *g_notifyRelay = nil;
static VCVideoEnhancer    *g_enhancer = nil;      // ★ 新增

// ═══ 进程识别 ═══
static inline BOOL IsMediaServerD(void) {
    static BOOL once, result; static dispatch_once_t token;
    dispatch_once(&token, ^{ result = [[[NSProcessInfo processInfo] processName] isEqualToString:@"mediaserverd"]; });
    return result;
}
static inline BOOL IsSpringBoard(void) {
    static BOOL once, result; static dispatch_once_t token;
    dispatch_once(&token, ^{ result = [[[NSProcessInfo processInfo] processName] isEqualToString:@"SpringBoard"]; });
    return result;
}

// ═══ 核心帧处理: 获取 → 增强 → 覆写 ═══
static CVPixelBufferRef GetEnhancedFrame(void) {
    CVPixelBufferRef raw = [g_videoSource copyCurrentFrame];
    if (!raw) return NULL;
    if (g_enhancer) {
        CVPixelBufferRef enhanced = [g_enhancer processPixelBuffer:raw];
        CVPixelBufferRelease(raw);
        return enhanced; // caller must release
    }
    return raw;
}

// ═══ 设置变更回调 ═══
static void OnSettingsReload(CFNotificationCenterRef c, void *o, CFStringRef n,
                             const void *obj, CFDictionaryRef ui) {
    [g_settings reloadFromDisk];
    [g_enhancer loadPreferences];  // ★ 重新加载增强器设置
    BOOL enabled = g_settings.enabled;
    NSString *path = g_settings.mediaPath;
    VCVideoSourceType type = g_settings.sourceType;
    NSLog(@"[VCamReborn] Settings: enabled=%d type=%ld path=%@", enabled, (long)type, path);

    if (IsMediaServerD()) {
        [g_videoSource stop];
        g_mediaHook.replacementBlock = nil;
        if (enabled && type != VCVideoSourceTypeNone) {
            [g_videoSource loadSource:type path:path];
            g_mediaHook.replacementBlock = ^BOOL(CMSampleBufferRef sbuf) {
                CVPixelBufferRef frame = GetEnhancedFrame();   // ★ 增强后覆写
                if (!frame) return NO;
                BOOL ok = [g_frameBuffer overwriteSampleBuffer:sbuf withPixelBuffer:frame];
                CVPixelBufferRelease(frame);
                return ok;
            };
        }
    }

    if (IsSpringBoard()) {
        g_clientHook.replacementBlock = g_settings.enabled ? ^CMSampleBufferRef(CMSampleBufferRef o) {
            CVPixelBufferRef f = GetEnhancedFrame();
            if (!f) return nil;
            CMSampleBufferRef r = [g_frameBuffer convertPixelBufferToSampleBuffer:f template:o];
            CVPixelBufferRelease(f);
            return r;
        } : nil;

        dispatch_async(dispatch_get_main_queue(), ^{
            if (g_settings.floatingBallEnabled && !g_floatingBall) {
                g_floatingBall = [[VCFloatingBall alloc] init]; [g_floatingBall show];
            }
            if (!g_settings.floatingBallEnabled && g_floatingBall) {
                [g_floatingBall hide]; g_floatingBall = nil;
            }
        });
    }
}

// ═══ mediaserverd 初始化 ═══
static void InitMediaServerD(void) {
    NSLog(@"[VCamReborn] ▸ mediaserverd init...");
    g_settings     = [VCSettingsManager shared];
    g_videoSource  = [[VCVideoSource alloc] init];
    g_frameBuffer  = [[VCFrameBuffer alloc] init];
    g_notifyRelay  = [[VCNotifyRelay alloc] init];
    g_enhancer     = [[VCVideoEnhancer alloc] init];   // ★

    [g_settings reloadFromDisk];
    [g_enhancer loadPreferences];

    g_mediaHook = [[VCMediaServerHook alloc] init];
    [g_mediaHook install];

    if (g_settings.enabled && g_settings.sourceType != VCVideoSourceTypeNone) {
        [g_videoSource loadSource:g_settings.sourceType path:g_settings.mediaPath];
        g_mediaHook.replacementBlock = ^BOOL(CMSampleBufferRef sbuf) {
            CVPixelBufferRef f = GetEnhancedFrame();
            if (!f) return NO;
            BOOL ok = [g_frameBuffer overwriteSampleBuffer:sbuf withPixelBuffer:f];
            CVPixelBufferRelease(f);
            return ok;
        };
    }
    [[NSNotificationCenter defaultCenter] addObserverForName:@"VCamSettingsChanged"
        object:nil queue:[NSOperationQueue mainQueue]
        usingBlock:^(NSNotification *n) { OnSettingsReload(NULL,NULL,NULL,NULL,NULL); }];
    NSLog(@"[VCamReborn] ✓ mediaserverd ready (enhancer integrated)");
}

// ═══ SpringBoard 初始化 ═══
static void InitSpringBoard(void) {
    NSLog(@"[VCamReborn] ▸ SpringBoard init...");
    g_settings     = [VCSettingsManager shared];
    g_videoSource  = [[VCVideoSource alloc] init];
    g_frameBuffer  = [[VCFrameBuffer alloc] init];
    g_notifyRelay  = [[VCNotifyRelay alloc] init];
    g_enhancer     = [[VCVideoEnhancer alloc] init];   // ★

    [g_settings reloadFromDisk];
    [g_enhancer loadPreferences];

    g_clientHook = [[VCCameraClientHook alloc] init];
    [g_clientHook install];

    if (g_settings.enabled && g_settings.sourceType != VCVideoSourceTypeNone) {
        [g_videoSource loadSource:g_settings.sourceType path:g_settings.mediaPath];
        g_clientHook.replacementBlock = ^CMSampleBufferRef(CMSampleBufferRef o) {
            CVPixelBufferRef f = GetEnhancedFrame();
            if (!f) return nil;
            CMSampleBufferRef r = [g_frameBuffer convertPixelBufferToSampleBuffer:f template:o];
            CVPixelBufferRelease(f);
            return r;
        };
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3*NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (g_settings.floatingBallEnabled) { g_floatingBall = [[VCFloatingBall alloc] init]; [g_floatingBall show]; }
    });
    [[NSNotificationCenter defaultCenter] addObserverForName:@"VCamSettingsChanged"
        object:nil queue:[NSOperationQueue mainQueue]
        usingBlock:^(NSNotification *n) { OnSettingsReload(NULL,NULL,NULL,NULL,NULL); }];
    NSLog(@"[VCamReborn] ✓ SpringBoard ready (enhancer integrated)");
}

// ═══ 音量键双击 ═══
%hook VolumeControl
- (void)increaseVolume {
    %orig;
    if (!IsSpringBoard()) return;
    static NSTimeInterval lt = 0; NSTimeInterval n = [[NSDate date] timeIntervalSince1970];
    if (n - lt < 0.35) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!g_floatingBall || g_floatingBall.hidden) {
                g_floatingBall = [[VCFloatingBall alloc] init]; [g_floatingBall show];
            } else { [g_notifyRelay postSettingsChanged]; }
        });
    } lt = n;
}
%end

%ctor { @autoreleasepool { if (IsMediaServerD()) InitMediaServerD(); if (IsSpringBoard()) InitSpringBoard(); } }
%dtor { [g_mediaHook uninstall]; [g_clientHook uninstall]; [g_videoSource stop]; [g_floatingBall hide]; }
