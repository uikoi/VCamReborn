// VCSettingsManager.m
#import "VCSettingsManager.h"

static NSString *const kPrefsPath = @"/var/mobile/Library/Preferences/com.vcam.reborn.plist";

@implementation VCSettingsManager
+ (instancetype)shared { static id i; static dispatch_once_t t; dispatch_once(&t,^{i=[self new];}); return i; }

- (instancetype)init { self = [super init]; if (self) { [self reloadFromDisk]; } return self; }

- (BOOL)enabled {
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:kPrefsPath];
    return [d[@"enabled"] boolValue];
}

- (VCVideoSourceType)sourceType {
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:kPrefsPath];
    NSString *t = d[@"sourceType"] ?: @"none";
    if ([t isEqual:@"video"]) return VCVideoSourceTypeVideo;
    if ([t isEqual:@"image"]) return VCVideoSourceTypeImage;
    return VCVideoSourceTypeNone;
}

- (NSString *)mediaPath {
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:kPrefsPath];
    return d[@"mediaPath"] ?: @"/var/mobile/Media/DCIM/vcam.mp4";
}

- (BOOL)floatingBallEnabled {
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:kPrefsPath];
    return d[@"floatingBallEnabled"] ? [d[@"floatingBallEnabled"] boolValue] : YES;
}

- (BOOL)loopPlayback {
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:kPrefsPath];
    return d[@"loopPlayback"] ? [d[@"loopPlayback"] boolValue] : YES;
}

- (void)reloadFromDisk { /* values read lazily */ }

- (void)saveEnabled:(BOOL)enabled type:(VCVideoSourceType)type path:(NSString *)path {
    NSString *typeStr = type == VCVideoSourceTypeVideo ? @"video" : (type == VCVideoSourceTypeImage ? @"image" : @"none");
    NSDictionary *d = @{@"enabled":@(enabled), @"sourceType":typeStr, @"mediaPath":path?:@"",
                        @"floatingBallEnabled":@(self.floatingBallEnabled), @"loopPlayback":@(self.loopPlayback)};
    [d writeToFile:kPrefsPath atomically:YES];
}

@end
