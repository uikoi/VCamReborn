// VCNotifyRelay.m - 进程间通知实现 (使用 CFNotificationCenterGetDarwinNotifyCenter)
#import "VCNotifyRelay.h"

@implementation VCNotifyRelay

- (void)postSettingsChanged {
    CFNotificationCenterPostNotification(
        CFNotificationCenterGetDarwinNotifyCenter(),
        CFSTR("com.vcam.reborn.settingsChanged"),
        NULL, NULL, YES);
    NSLog(@"[VCamReborn] Settings change notification posted (cross-process)");
}

@end
