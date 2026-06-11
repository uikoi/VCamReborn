// VCFloatingBall.h - 悬浮球 (参考 lxxsoufahk/VCam 贴边吸附技术)
#import <UIKit/UIKit.h>
@interface VCFloatingBall : NSObject
@property (nonatomic, readonly) BOOL isHidden;
@property (nonatomic, readonly) BOOL isMinimized;
- (void)show;
- (void)hide;
- (void)expand;
- (void)minimize;
@end
