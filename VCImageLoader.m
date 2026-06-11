// VCImageLoader.m
#import "VCImageLoader.h"
#import <CoreImage/CoreImage.h>
#import <ImageIO/ImageIO.h>

@implementation VCImageLoader

+ (CVPixelBufferRef)loadImageAtPath:(NSString *)path {
    CGImageSourceRef src = CGImageSourceCreateWithURL((CFURLRef)[NSURL fileURLWithPath:path], NULL);
    if (!src) return NULL;
    CGImageRef img = CGImageSourceCreateImageAtIndex(src, 0, NULL);
    CFRelease(src);
    if (!img) return NULL;

    size_t w = CGImageGetWidth(img), h = CGImageGetHeight(img);
    CVPixelBufferRef buf = NULL;
    NSDictionary *attrs = @{(id)kCVPixelBufferIOSurfacePropertiesKey: @{}};
    CVPixelBufferCreate(kCFAllocatorDefault, w, h, kCVPixelFormatType_32BGRA, (CFDictionaryRef)attrs, &buf);
    if (buf) {
        CIImage *ci = [CIImage imageWithCGImage:img];
        CIContext *ctx = [CIContext context];
        [ctx render:ci toCVPixelBuffer:buf];
    }
    CGImageRelease(img);
    return buf;
}

+ (CVPixelBufferRef)loadImageAtPath:(NSString *)path targetSize:(CGSize)size {
    CVPixelBufferRef src = [self loadImageAtPath:path];
    if (!src) return NULL;
    if (CVPixelBufferGetWidth(src) == (size_t)size.width && CVPixelBufferGetHeight(src) == (size_t)size.height)
        return src;

    CVPixelBufferRef dst = NULL;
    NSDictionary *attrs = @{(id)kCVPixelBufferIOSurfacePropertiesKey: @{}};
    CVPixelBufferCreate(kCFAllocatorDefault, (size_t)size.width, (size_t)size.height,
                        kCVPixelFormatType_32BGRA, (CFDictionaryRef)attrs, &dst);
    if (dst) {
        CIImage *ci = [CIImage imageWithCVPixelBuffer:src];
        CIImage *scaled = [ci imageByApplyingTransform:CGAffineTransformMakeScale(size.width/CVPixelBufferGetWidth(src), size.height/CVPixelBufferGetHeight(src))];
        [[CIContext context] render:scaled toCVPixelBuffer:dst];
    }
    CVPixelBufferRelease(src);
    return dst;
}

@end
