// VCSettingsManager.h - 设置管理器

#import <Foundation/Foundation.h>
#import "VCVideoSource.h"

@interface VCSettingsManager : NSObject
+ (instancetype)shared;

@property (nonatomic, readonly) BOOL enabled;
@property (nonatomic, readonly) VCVideoSourceType sourceType;
@property (nonatomic, readonly) NSString *mediaPath;
@property (nonatomic, readonly) BOOL floatingBallEnabled;
@property (nonatomic, readonly) BOOL loopPlayback;

- (void)reloadFromDisk;
- (void)saveEnabled:(BOOL)enabled type:(VCVideoSourceType)type path:(NSString *)path;
@end
