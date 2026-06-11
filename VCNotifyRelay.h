// VCNotifyRelay.h - 进程间通知中转 (mediaserverd ↔ SpringBoard)
#import <Foundation/Foundation.h>
@interface VCNotifyRelay : NSObject
- (void)postSettingsChanged;
@end
