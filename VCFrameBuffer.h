// VCFrameBuffer.h - 帧缓冲操作工具
// 核心功能: 原地覆写CVPixelBuffer + 转换像素格式 + 创建sample buffer

#import <Foundation/Foundation.h>
#import <CoreMedia/CoreMedia.h>
#import <CoreVideo/CoreVideo.h>

@interface VCFrameBuffer : NSObject

/// 原地覆写 sample buffer 中的像素数据 (保留时间戳和元数据)
- (BOOL)overwriteSampleBuffer:(CMSampleBufferRef)sampleBuffer
              withPixelBuffer:(CVPixelBufferRef)replacement;

/// 将 CVPixelBuffer 转换为 CMSampleBuffer (新建, 用于应用层替换)
- (CMSampleBufferRef)convertPixelBufferToSampleBuffer:(CVPixelBufferRef)pixelBuffer
                                             template:(CMSampleBufferRef)templateBuffer;

/// 创建空的指定尺寸像素缓冲
+ (CVPixelBufferRef)createPixelBufferWithSize:(CGSize)size
                                       format:(OSType)format
                                    poolCache:(CVPixelBufferPoolRef _Nullable *)pool;

/// 将 CIImage 渲染到像素缓冲
+ (void)renderImage:(CIImage *)image toPixelBuffer:(CVPixelBufferRef)buffer;

@end
