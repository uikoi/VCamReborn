// VCVideoEnhancer.m - 视频帧增强处理器实现
// CoreImage GPU 加速 → 不影响 mediaserverd 实时管线
//
// 取色链路: 原始帧 → CIAreaAverage(采样区) → 提取 RGB → CIConstantColorGenerator → CISourceOverCompositing
// 纠正链路: 原始帧 → CIAutoEnhance / CIColorControls / CIWhitePointAdjust → CIGammaAdjust → CISharpenLuminance

#import "VCVideoEnhancer.h"
#import <CoreImage/CoreImage.h>
#import <Accelerate/Accelerate.h>
#import <UIKit/UIKit.h>

static NSString *const kPrefsKey = @"VCamReborn.Enhancer";

@interface VCVideoEnhancer () {
    CIContext *_ciContext;
    CIFilter  *_colorOverlayFilter;
    CIFilter  *_blendFilter;
    CIFilter  *_colorControlsFilter;
    CIFilter  *_gammaFilter;
    CIFilter  *_sharpenFilter;
    CIFilter  *_whiteBalanceFilter;
    CIColor   *_cachedOverlayColor;
    CGColorSpaceRef _colorSpace;
}
@property (nonatomic, assign) size_t lastInputWidth;
@property (nonatomic, assign) size_t lastInputHeight;
@end

@implementation VCVideoEnhancer

- (instancetype)init {
    self = [super init];
    if (self) {
        _ciContext = [CIContext contextWithOptions:@{
            kCIContextWorkingColorSpace: (id)kCFNull,
            kCIContextPriorityRequestLow: @YES  // 低优先级,不抢主线程
        }];
        _colorSpace = CGColorSpaceCreateDeviceRGB();
        _colorOverlayAlpha = 0.15;
        _screenPickPoint = CGPointMake(0.5, 0.5);
        _manualColor = @[@0.0, @0.0, @0.0];
        _brightness = 0.0;
        _contrast = 1.0;
        _saturation = 1.0;
        _gamma = 1.0;
        
        // 预创建滤镜 (复用实例避免每帧创建开销)
        _colorControlsFilter = [CIFilter filterWithName:@"CIColorControls"];
        [_colorControlsFilter setDefaults];
        
        _gammaFilter = [CIFilter filterWithName:@"CIGammaAdjust"];
        [_gammaFilter setDefaults];
        
        _sharpenFilter = [CIFilter filterWithName:@"CISharpenLuminance"];
        [_sharpenFilter setDefaults];
        
        _blendFilter = [CIFilter filterWithName:@"CISourceOverCompositing"];
        [_blendFilter setDefaults];
        
        [self loadPreferences];
    }
    return self;
}

- (void)dealloc {
    if (_colorSpace) CGColorSpaceRelease(_colorSpace);
}

#pragma mark - 主处理入口

- (CVPixelBufferRef)processPixelBuffer:(CVPixelBufferRef)input {
    if (!input) return NULL;
    
    size_t w = CVPixelBufferGetWidth(input);
    size_t h = CVPixelBufferGetHeight(input);
    if (w == 0 || h == 0) return NULL;
    
    CIImage *ciInput = [CIImage imageWithCVPixelBuffer:input];
    CIImage *result = ciInput;
    
    // ── 第一步: 画面纠正 (先纠正, 后打色) ──
    if (_correctMode != VCAutoCorrectModeNone) {
        result = [self applyCorrection:result];
    }
    
    // ── 第二步: 颜色叠加 ──
    if (_colorPickMode != VCColorPickModeNone) {
        result = [self applyColorOverlay:result fromInput:ciInput size:CGSizeMake(w, h)];
    }
    
    // ── 第三步: 可选锐化 ──
    if (_sharpenEnabled) {
        [_sharpenFilter setValue:result forKey:kCIInputImageKey];
        [_sharpenFilter setValue:@(0.4) forKey:kCIInputSharpnessKey];
        result = _sharpenFilter.outputImage;
    }
    
    if (!result || result == ciInput) return NULL;
    
    // 渲染到新缓冲
    CVPixelBufferRef output = NULL;
    NSDictionary *attrs = @{(id)kCVPixelBufferIOSurfacePropertiesKey: @{}};
    CVPixelBufferCreate(kCFAllocatorDefault, w, h,
                        CVPixelBufferGetPixelFormatType(input),
                        (CFDictionaryRef)attrs, &output);
    if (!output) return NULL;
    
    [_ciContext render:result toCVPixelBuffer:output];
    return output;
}

#pragma mark - 画面纠正

- (CIImage *)applyCorrection:(CIImage *)input {
    CIImage *result = input;
    
    if (_correctMode == VCAutoCorrectModeAuto) {
        // CIAutoEnhance 自动分析并修正
        NSDictionary *adjustments = [input autoAdjustmentFiltersWithOptions:@{
            kCIImageAutoAdjustEnhance: @YES,
            kCIImageAutoAdjustRedEye: @NO
        }];
        for (CIFilter *f in [adjustments allValues]) {
            [f setValue:result forKey:kCIInputImageKey];
            result = f.outputImage;
        }
    }
    
    if (_correctMode == VCAutoCorrectModeManual) {
        // 手动参数
        [_colorControlsFilter setValue:result forKey:kCIInputImageKey];
        [_colorControlsFilter setValue:@(_brightness) forKey:kCIInputBrightnessKey];
        [_colorControlsFilter setValue:@(_contrast)   forKey:kCIInputContrastKey];
        [_colorControlsFilter setValue:@(_saturation) forKey:kCIInputSaturationKey];
        result = _colorControlsFilter.outputImage;
        
        if (_gamma != 1.0) {
            [_gammaFilter setValue:result forKey:kCIInputImageKey];
            [_gammaFilter setValue:@(_gamma) forKey:@"inputPower"];
            result = _gammaFilter.outputImage;
        }
    }
    
    if (_autoWhiteBalance) {
        if (!_whiteBalanceFilter) {
            _whiteBalanceFilter = [CIFilter filterWithName:@"CIWhitePointAdjust"];
            [_whiteBalanceFilter setDefaults];
        }
        // 计算帧的平均色温来自动调整白平衡
        CIVector *extent = [CIVector vectorWithCGRect:[input extent]];
        CIFilter *avgFilter = [CIFilter filterWithName:@"CIAreaAverage"];
        [avgFilter setValue:input forKey:kCIInputImageKey];
        [avgFilter setValue:extent forKey:kCIInputExtentKey];
        CIImage *avgColor = avgFilter.outputImage;
        
        // 从平均色提取白点
        // (实际通过取像素值判断: 如果偏暖则加蓝,偏冷则加红)
        CIColor *avgCiColor = [self extractColorFromImage:avgColor];
        CGFloat r = [avgCiColor red], g = [avgCiColor green], b = [avgCiColor blue];
        
        // 计算需要补正的值使 RGB 趋近中性灰
        CGFloat maxC = MAX(MAX(r, g), b) + 0.001;
        CGFloat targetR = r / maxC;
        CGFloat targetG = g / maxC;
        CGFloat targetB = b / maxC;
        
        // 温和的修正 (不完全拉到纯白,保留环境色调)
        CGFloat blend = 0.3;
        CGFloat wr = 1.0 + (1.0 - targetR) * blend;
        CGFloat wg = 1.0 + (1.0 - targetG) * blend;
        CGFloat wb = 1.0 + (1.0 - targetB) * blend;
        
        [_whiteBalanceFilter setValue:result forKey:kCIInputImageKey];
        [_whiteBalanceFilter setValue:[CIColor colorWithRed:wr green:wg blue:wb] forKey:@"inputColor"];
        result = _whiteBalanceFilter.outputImage;
    }
    
    if (_correctMode == VCAutoCorrectModeColorMatch && _referenceImagePath) {
        result = [self colorMatch:result toReference:_referenceImagePath];
    }
    
    return result;
}

- (CIImage *)colorMatch:(CIImage *)source toReference:(NSString *)refPath {
    // 从参考图片取色, 匹配到源图像
    CIImage *refImage = [CIImage imageWithContentsOfURL:[NSURL fileURLWithPath:refPath]];
    if (!refImage) return source;
    
    CIVector *extent = [CIVector vectorWithCGRect:[refImage extent]];
    CIFilter *avgF = [CIFilter filterWithName:@"CIAreaAverage"];
    [avgF setValue:refImage forKey:kCIInputImageKey];
    [avgF setValue:extent forKey:kCIInputExtentKey];
    
    CIColor *refColor = [self extractColorFromImage:avgF.outputImage];
    CIColor *srcColor = [self extractColorFromImage:source];
    
    // 用色彩矩阵匹配
    CIFilter *matrixFilter = [CIFilter filterWithName:@"CIColorMatrix"];
    [matrixFilter setValue:source forKey:kCIInputImageKey];
    
    CGFloat refR = [refColor red], refG = [refColor green], refB = [refColor blue];
    CGFloat srcR = [srcColor red], srcG = [srcColor green], srcB = [srcColor blue];
    
    // 构建色彩变换矩阵
    CGFloat blend = 0.5;
    [matrixFilter setValue:[CIVector vectorWithX:1+(refR-srcR)*blend Y:(refG-srcG)*blend*0 Z:(refB-srcB)*blend*0 W:0] forKey:@"inputRVector"];
    [matrixFilter setValue:[CIVector vectorWithX:(refR-srcR)*blend*0 Y:1+(refG-srcG)*blend Z:(refB-srcB)*blend*0 W:0] forKey:@"inputGVector"];
    [matrixFilter setValue:[CIVector vectorWithX:(refR-srcR)*blend*0 Y:(refG-srcG)*blend*0 Z:1+(refB-srcB)*blend W:0] forKey:@"inputBVector"];
    [matrixFilter setValue:[CIVector vectorWithX:0 Y:0 Z:0 W:1] forKey:@"inputAVector"];
    
    return matrixFilter.outputImage;
}

#pragma mark - 颜色叠加

- (CIImage *)applyColorOverlay:(CIImage *)result fromInput:(CIImage *)input size:(CGSize)size {
    CIColor *overlayColor = nil;
    
    switch (_colorPickMode) {
        case VCColorPickModeSolid: {
            CGFloat r = _manualColor.count > 0 ? [_manualColor[0] floatValue] : 0;
            CGFloat g = _manualColor.count > 1 ? [_manualColor[1] floatValue] : 0;
            CGFloat b = _manualColor.count > 2 ? [_manualColor[2] floatValue] : 0;
            overlayColor = [CIColor colorWithRed:r green:g blue:b alpha:_colorOverlayAlpha];
            break;
        }
        case VCColorPickModeFromScreen: {
            // 从当前帧的指定位置采样
            CGRect sampleRect = CGRectMake(
                _screenPickPoint.x * size.width  - 10,
                _screenPickPoint.y * size.height - 10,
                20, 20);
            CIFilter *avgF = [CIFilter filterWithName:@"CIAreaAverage"];
            [avgF setValue:input forKey:kCIInputImageKey];
            [avgF setValue:[CIVector vectorWithCGRect:sampleRect] forKey:kCIInputExtentKey];
            CIColor *sampled = [self extractColorFromImage:avgF.outputImage];
            overlayColor = [CIColor colorWithRed:[sampled red] green:[sampled green] blue:[sampled blue] alpha:_colorOverlayAlpha];
            break;
        }
        case VCColorPickModeFromReference: {
            if (_referenceImagePath) {
                CIImage *ref = [CIImage imageWithContentsOfURL:[NSURL fileURLWithPath:_referenceImagePath]];
                if (ref) {
                    CIVector *extent = [CIVector vectorWithCGRect:[ref extent]];
                    CIFilter *avgF = [CIFilter filterWithName:@"CIAreaAverage"];
                    [avgF setValue:ref forKey:kCIInputImageKey];
                    [avgF setValue:extent forKey:kCIInputExtentKey];
                    CIColor *sampled = [self extractColorFromImage:avgF.outputImage];
                    overlayColor = [CIColor colorWithRed:[sampled red] green:[sampled green] blue:[sampled blue] alpha:_colorOverlayAlpha];
                }
            }
            break;
        }
        default:
            break;
    }
    
    if (!overlayColor) return result;
    _cachedOverlayColor = overlayColor;
    
    // 生成纯色图并混合
    CIFilter *colorGen = [CIFilter filterWithName:@"CIConstantColorGenerator"];
    [colorGen setValue:overlayColor forKey:kCIInputColorKey];
    CIImage *colorImage = [colorGen.outputImage imageByCroppingToRect:CGRectMake(0, 0, size.width, size.height)];
    
    [_blendFilter setValue:colorImage forKey:kCIInputImageKey];
    [_blendFilter setValue:result forKey:kCIInputBackgroundImageKey];
    
    return _blendFilter.outputImage;
}

#pragma mark - 颜色采样工具

- (NSArray<NSNumber *> *)sampleColorFromBuffer:(CVPixelBufferRef)buffer atRect:(CGRect)rect {
    CIImage *img = [CIImage imageWithCVPixelBuffer:buffer];
    CIFilter *avg = [CIFilter filterWithName:@"CIAreaAverage"];
    [avg setValue:img forKey:kCIInputImageKey];
    [avg setValue:[CIVector vectorWithCGRect:rect] forKey:kCIInputExtentKey];
    CIColor *c = [self extractColorFromImage:avg.outputImage];
    return @[@([c red]), @([c green]), @([c blue])];
}

- (CIColor *)extractColorFromImage:(CIImage *)image {
    if (!image) return [CIColor colorWithRed:0 green:0 blue:0];
    
    // 渲染1x1像素到 CPU 可读缓冲
    size_t w = 1, h = 1;
    uint8_t rgba[4] = {0};
    [_ciContext render:image
           toBitmap:rgba
           rowBytes:4
             bounds:CGRectMake(0, 0, w, h)
             format:kCIFormatRGBA8
         colorSpace:_colorSpace];
    
    return [CIColor colorWithRed:rgba[0]/255.0 green:rgba[1]/255.0 blue:rgba[2]/255.0 alpha:rgba[3]/255.0];
}

#pragma mark - 持久化

- (void)savePreferences {
    NSDictionary *prefs = @{
        @"colorPickMode":        @(_colorPickMode),
        @"colorOverlayAlpha":    @(_colorOverlayAlpha),
        @"screenPickPointX":     @(_screenPickPoint.x),
        @"screenPickPointY":     @(_screenPickPoint.y),
        @"manualColor":          _manualColor ?: @[@0,@0,@0],
        @"referenceImagePath":   _referenceImagePath ?: @"",
        @"correctMode":          @(_correctMode),
        @"brightness":           @(_brightness),
        @"contrast":             @(_contrast),
        @"saturation":           @(_saturation),
        @"gamma":                @(_gamma),
        @"autoWhiteBalance":     @(_autoWhiteBalance),
        @"sharpenEnabled":       @(_sharpenEnabled),
    };
    
    NSString *path = [@"/var/mobile/Library/Preferences" stringByAppendingPathComponent:[kPrefsKey stringByAppendingString:@".plist"]];
    [prefs writeToFile:path atomically:YES];
    NSLog(@"[VCamReborn] Enhancer preferences saved");
}

- (void)loadPreferences {
    NSString *path = [@"/var/mobile/Library/Preferences" stringByAppendingPathComponent:[kPrefsKey stringByAppendingString:@".plist"]];
    NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:path];
    if (!prefs) return;
    
    _colorPickMode       = [prefs[@"colorPickMode"] integerValue];
    _colorOverlayAlpha   = [prefs[@"colorOverlayAlpha"] floatValue];
    _screenPickPoint     = CGPointMake([prefs[@"screenPickPointX"] floatValue],
                                       [prefs[@"screenPickPointY"] floatValue]);
    _manualColor         = prefs[@"manualColor"];
    _referenceImagePath  = prefs[@"referenceImagePath"];
    if ([_referenceImagePath length] == 0) _referenceImagePath = nil;
    
    _correctMode         = [prefs[@"correctMode"] integerValue];
    _brightness          = [prefs[@"brightness"] floatValue];
    _contrast            = [prefs[@"contrast"] floatValue] ?: 1.0;
    _saturation          = [prefs[@"saturation"] floatValue] ?: 1.0;
    _gamma               = [prefs[@"gamma"] floatValue] ?: 1.0;
    _autoWhiteBalance    = [prefs[@"autoWhiteBalance"] boolValue];
    _sharpenEnabled      = [prefs[@"sharpenEnabled"] boolValue];
    
    NSLog(@"[VCamReborn] Enhancer loaded: pickMode=%ld correctMode=%ld", (long)_colorPickMode, (long)_correctMode);
}

@end
