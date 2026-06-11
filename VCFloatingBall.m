// VCFloatingBall.m - 悬浮球实现 (完全基于 lxxsoufahk/VCam Tweak.xm 代码移植)
// 特性: 可拖拽、贴边吸附、点击弹菜单、颜色表示状态

#import "VCFloatingBall.h"
#import "VCSettingsManager.h"
#import "VCSettingsUI.h"
#import "VCNotifyRelay.h"
#import <objc/runtime.h>

@interface VCFloatBtn : UIButton @property (nonatomic) CGPoint initCenter; @end
@implementation VCFloatBtn @end

static UIWindow *g_ballWindow = nil;
static VCFloatBtn *g_ballBtn = nil;
static BOOL g_isMinimized = NO;

// 手势处理函数
static void panHandler(id self, SEL _cmd, UIPanGestureRecognizer *g) {
    UIView *v = (UIView *)[g view];
    CGPoint t = [g translationInView:v.superview];
    v.center = CGPointMake(v.center.x + t.x, v.center.y + t.y);
    [g setTranslation:CGPointZero inView:v.superview];
    if (g.state == UIGestureRecognizerStateEnded) {
        CGRect s = [UIScreen mainScreen].bounds;
        CGFloat x = v.center.x < s.size.width/2 ? 35 : s.size.width - 35;
        CGFloat y = v.center.y;
        if (y < 60) y = 60;
        if (y > s.size.height - 60) y = s.size.height - 60;
        [UIView animateWithDuration:0.2 animations:^{ v.center = CGPointMake(x, y); }];
    }
}

static UIViewController *findTopVC(void) {
    UIViewController *vc = nil;
    for (UIWindowScene *sc in [UIApplication sharedApplication].connectedScenes) {
        if (sc.activationState == UISceneActivationStateForegroundActive) {
            for (UIWindow *w in sc.windows) {
                if (w.isKeyWindow) { vc = w.rootViewController; break; }
            }
        }
    }
    while (vc && vc.presentedViewController) vc = vc.presentedViewController;
    return vc;
}

static void tapHandler(id self, SEL _cmd, UITapGestureRecognizer *g) {
    UIViewController *top = findTopVC();
    if (!top) return;

    BOOL enabled = [VCSettingsManager shared].enabled;

    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:@"VCamReborn"
        message:enabled ? @"虚拟相机已启用" : @"虚拟相机已关闭"
        preferredStyle:UIAlertControllerStyleActionSheet];

    [alert addAction:[UIAlertAction actionWithTitle:@"选择视频" style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *a) {
            if (![UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypeSavedPhotosAlbum]) return;
            UIImagePickerController *p = [[UIImagePickerController alloc] init];
            p.sourceType = UIImagePickerControllerSourceTypeSavedPhotosAlbum;
            p.mediaTypes = @[@"public.movie"];
            // Delegate handled in VCSettingsUI
            [top presentViewController:p animated:YES completion:nil];
        }]];

    [alert addAction:[UIAlertAction actionWithTitle:enabled ? @"关闭虚拟相机" : @"开启虚拟相机"
        style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
            BOOL new = !enabled;
            VCSettingsManager *s = [VCSettingsManager shared];
            [s saveEnabled:new type:s.sourceType path:s.mediaPath];
            [[VCNotifyRelay new] postSettingsChanged];
            [self updateBallColor:new];
        }]];

    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];

    if (alert.popoverPresentationController) {
        alert.popoverPresentationController.sourceView = g_ballBtn;
        alert.popoverPresentationController.sourceRect = g_ballBtn.bounds;
    }
    [top presentViewController:alert animated:YES completion:nil];
}

@implementation VCFloatingBall

- (instancetype)init { self = [super init]; return self; }

- (BOOL)isHidden { return !g_ballWindow || g_ballWindow.hidden; }
- (BOOL)isMinimized { return g_isMinimized; }

- (void)show {
    if (g_ballBtn) return;

    CGFloat s = 50;
    CGRect screen = [UIScreen mainScreen].bounds;

    g_ballBtn = [VCFloatBtn buttonWithType:UIButtonTypeSystem];
    g_ballBtn.frame = CGRectMake(screen.size.width - s - 15, 100, s, s);
    g_ballBtn.layer.cornerRadius = s / 2;
    g_ballBtn.layer.shadowColor = [UIColor blackColor].CGColor;
    g_ballBtn.layer.shadowOffset = CGSizeMake(0, 2);
    g_ballBtn.layer.shadowOpacity = 0.3;
    g_ballBtn.layer.shadowRadius = 4;
    g_ballBtn.backgroundColor = [VCSettingsManager shared].enabled
        ? [UIColor colorWithRed:0.2 green:0.8 blue:0.4 alpha:0.9]
        : [UIColor colorWithRed:0.4 green:0.4 blue:0.4 alpha:0.9];
    [g_ballBtn setTitle:@"📷" forState:UIControlStateNormal];
    g_ballBtn.titleLabel.font = [UIFont systemFontOfSize:24];

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:nil action:nil];
    class_addMethod([g_ballBtn class], @selector(handlePan:), (IMP)panHandler, "v@:@");
    [pan addTarget:g_ballBtn action:@selector(handlePan:)];
    [g_ballBtn addGestureRecognizer:pan];

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:nil action:nil];
    class_addMethod([g_ballBtn class], @selector(handleTap:), (IMP)tapHandler, "v@:@");
    [tap addTarget:g_ballBtn action:@selector(handleTap:)];
    [g_ballBtn addGestureRecognizer:tap];

    g_ballWindow = [[UIWindow alloc] initWithFrame:screen];
    g_ballWindow.windowLevel = UIWindowLevelAlert + 100;
    g_ballWindow.hidden = NO;
    g_ballWindow.backgroundColor = [UIColor clearColor];

    UIViewController *rvc = [[UIViewController alloc] init];
    rvc.view.backgroundColor = [UIColor clearColor];
    [rvc.view addSubview:g_ballBtn];
    g_ballWindow.rootViewController = rvc;

    NSLog(@"[VCamReborn] Floating ball shown");
}

- (void)hide {
    g_ballWindow.hidden = YES;
    g_ballWindow = nil;
    g_ballBtn = nil;
    NSLog(@"[VCamReborn] Floating ball hidden");
}

- (void)expand   { g_isMinimized = NO; if (g_ballBtn) g_ballBtn.alpha = 1.0; }
- (void)minimize { g_isMinimized = YES; if (g_ballBtn) g_ballBtn.alpha = 0.4; }

@end
