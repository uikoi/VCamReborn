// VCFrameBuffer.m - 帧缓冲操作实现
// 参考 vcam-ios 原地覆写 + lxxsoufahk/VCam 时间戳重打技术

#import "VCFrameBuffer.h"
#import <Accelerate/Accelerate.h>
#import <CoreImage/CoreImage.h>

@implementation VCFrameBuffer

- (BOOL)overwriteSampleBuffer:(CMSampleBufferRef)sampleBuffer
              withPixelBuffer:(CVPixelBufferRef)replacement {
    if (!sampleBuffer || !replacement) return NO;
    
    CVPixelBufferRef original = CMSampleBufferGetImageBuffer(sampleBuffer);
    if (!original) return NO;
    
    // Lock both buffers
    CVPixelBufferLockBaseAddress(original, 0);
    CVPixelBufferLockBaseAddress(replacement, kCVPixelBufferLock_ReadOnly);
    
    size_t origW = CVPixelBufferGetWidth(original);
    size_t origH = CVPixelBufferGetHeight(original);
    size_t replW = CVPixelBufferGetWidth(replacement);
    size_t replH = CVPixelBufferGetHeight(replacement);
    OSType origF = CVPixelBufferGetPixelFormatType(original);
    OSType replF = CVPixelBufferGetPixelFormatType(replacement);
    
    BOOL sameFormat = (origF == replF) && (origW == replW) && (origH == replH);
    
    if (sameFormat) {
        // Fast path: direct memcpy if same size and format
        [self copyPixelBuffer:replacement to:original];
    } else {
        // Slow path: use CoreImage to render with scaling
        CIImage *sourceImage = [CIImage imageWithCVPixelBuffer:replacement];
        CIContext *ciContext = [CIContext context];
        
        // Scale to fit (Aspect Fit)
        CGFloat scale = MIN(origW / replW, origH / replH);
        CGFloat scaledW = replW * scale;
        CGFloat scaledH = replH * scale;
        CGFloat offsetX = (origW - scaledW) / 2.0;
        CGFloat offsetY = (origH - scaledH) / 2.0;
        
        CIImage *scaled = [sourceImage imageByApplyingTransform:
            CGAffineTransformMake(scale, 0, 0, scale, offsetX, offsetY)];
        [ciContext render:scaled toCVPixelBuffer:original];
    }
    
    CVPixelBufferUnlockBaseAddress(replacement, kCVPixelBufferLock_ReadOnly);
    CVPixelBufferUnlockBaseAddress(original, 0);
    
    return YES;
}

- (void)copyPixelBuffer:(CVPixelBufferRef)src to:(CVPixelBufferRef)dst {
    if (CVPixelBufferIsPlanar(src)) {
        for (size_t plane = 0; plane < CVPixelBufferGetPlaneCount(src); plane++) {
            void *srcPtr = CVPixelBufferGetBaseAddressOfPlane(src, plane);
            void *dstPtr = CVPixelBufferGetBaseAddressOfPlane(dst, plane);
            size_t srcRow = CVPixelBufferGetBytesPerRowOfPlane(src, plane);
            size_t dstRow = CVPixelBufferGetBytesPerRowOfPlane(dst, plane);
            size_t h = CVPixelBufferGetHeightOfPlane(src, plane);
            for (size_t y = 0; y < h; y++) {
                memcpy((uint8_t *)dstPtr + y * dstRow, (uint8_t *)srcPtr + y * srcRow,
                       MIN(srcRow, dstRow));
            }
        }
    } else {
        void *srcPtr = CVPixelBufferGetBaseAddress(src);
        void *dstPtr = CVPixelBufferGetBaseAddress(dst);
        size_t size = CVPixelBufferGetDataSize(src);
        memcpy(dstPtr, srcPtr, MIN(size, CVPixelBufferGetDataSize(dst)));
    }
}

- (CMSampleBufferRef)convertPixelBufferToSampleBuffer:(CVPixelBufferRef)pixelBuffer
                                             template:(CMSampleBufferRef)templateBuffer {
    if (!pixelBuffer) return NULL;
    
    CMFormatDescriptionRef formatDesc = NULL;
    CMVideoFormatDescriptionCreateForImageBuffer(kCFAllocatorDefault, pixelBuffer, &formatDesc);
    if (!formatDesc) return NULL;
    
    CMTime pts = kCMTimeZero;
    CMTime dur = kCMTimeInvalid;
    if (templateBuffer) {
        pts = CMSampleBufferGetPresentationTimeStamp(templateBuffer);
        dur = CMSampleBufferGetDuration(templateBuffer);
    }
    if (CMTIME_IS_INVALID(pts)) pts = CMTimeMakeWithSeconds(CACurrentMediaTime(), 1000000);
    if (CMTIME_IS_INVALID(dur)) dur = CMTimeMake(1, 30);
    
    CMSampleTimingInfo timing = { .duration = dur, .presentationTimeStamp = pts, .decodeTimeStamp = pts };
    CMSampleBufferRef sbuf = NULL;
    CMSampleBufferCreateForImageBuffer(kCFAllocatorDefault, pixelBuffer, YES, NULL, NULL,
                                       formatDesc, &timing, &sbuf);
    CFRelease(formatDesc);
    return sbuf;
}

+ (CVPixelBufferRef)createPixelBufferWithSize:(CGSize)size
                                       format:(OSType)format
                                    poolCache:(CVPixelBufferPoolRef *)pool {
    CVPixelBufferRef buf = NULL;
    if (pool && *pool) {
        CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, *pool, &buf);
    }
    if (!buf) {
        NSDictionary *attrs = @{(id)kCVPixelBufferIOSurfacePropertiesKey: @{}};
        CVPixelBufferCreate(kCFAllocatorDefault, (size_t)size.width, (size_t)size.height,
                           format, (CFDictionaryRef)attrs, &buf);
    }
    return buf;
}

+ (void)renderImage:(CIImage *)image toPixelBuffer:(CVPixelBufferRef)buffer {
    CIContext *ctx = [CIContext contextWithOptions:@{kCIContextWorkingColorSpace: (id)kCFNull}];
    [ctx render:image toCVPixelBuffer:buffer];
}

@end
