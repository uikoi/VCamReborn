// VCImageLoader.h - 图片加载器
#import <Foundation/Foundation.h>
#import <CoreVideo/CoreVideo.h>

@interface VCImageLoader : NSObject
+ (CVPixelBufferRef)loadImageAtPath:(NSString *)path; // caller must release
+ (CVPixelBufferRef)loadImageAtPath:(NSString *)path targetSize:(CGSize)size; // scaled
@end
