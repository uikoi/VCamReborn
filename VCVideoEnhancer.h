// VCVideoEnhancer.h - 视频帧增强处理器
// 功能: 屏幕取色打色 + 自动画面纠正
// 原理: 在 BWNodeOutput 帧覆写后、交付前，用 CoreImage GPU 滤镜链处理

#import <Foundation/Foundation.h>
#import <CoreMedia/CoreMedia.h>
#import <CoreVideo/CoreVideo.h>

NS_ASSUME_NONNULL_BEGIN

/// 取色模式
typedef NS_ENUM(NSInteger, VCColorPickMode) {
    VCColorPickModeNone,          // 不打色
    VCColorPickModeSolid,         // 纯色覆盖 (带透明度)
    VCColorPickModeFromScreen,    // 从屏幕指定位置取色
    VCColorPickModeFromReference, // 从参考图片取色
};

/// 纠正模式
typedef NS_ENUM(NSInteger, VCAutoCorrectMode) {
    VCAutoCorrectModeNone,        // 不纠正
    VCAutoCorrectModeAuto,        // CIAutoEnhance 自动增强
    VCAutoCorrectModeManual,      // 手动调整参数
    VCAutoCorrectModeColorMatch,  // 色彩匹配 (匹配到参考色)
};

@interface VCVideoEnhancer : NSObject

// ── 取色配置 ──
@property (nonatomic, assign) VCColorPickMode colorPickMode;
@property (nonatomic, assign) CGFloat colorOverlayAlpha;     // 打色透明度 0.0~1.0
@property (nonatomic, assign) CGPoint screenPickPoint;       // 屏幕取色坐标 (0~1)
@property (nonatomic, strong, nullable) NSArray<NSNumber *> *manualColor; // [R,G,B] 0~1
@property (nonatomic, copy,   nullable) NSString *referenceImagePath;

// ── 画面纠正配置 ──
@property (nonatomic, assign) VCAutoCorrectMode correctMode;
@property (nonatomic, assign) CGFloat brightness;    // -1.0~1.0
@property (nonatomic, assign) CGFloat contrast;      // 0.25~4.0
@property (nonatomic, assign) CGFloat saturation;    // 0.0~2.0
@property (nonatomic, assign) CGFloat gamma;          // 0.1~5.0
@property (nonatomic, assign) BOOL autoWhiteBalance;  // 自动白平衡
@property (nonatomic, assign) BOOL sharpenEnabled;    // 锐化

// ── 处理 ──
/// 处理单个像素缓冲 (在 mediaserverd 帧线程中调用)
- (CVPixelBufferRef)processPixelBuffer:(CVPixelBufferRef)input;

/// 从当前帧取色 (分析像素,返回 [R,G,B])
- (NSArray<NSNumber *> *)sampleColorFromBuffer:(CVPixelBufferRef)buffer
                                        atRect:(CGRect)rect;

/// 保存处理参数到 plist
- (void)savePreferences;

/// 从 plist 加载参数
- (void)loadPreferences;

@end

NS_ASSUME_NONNULL_END
