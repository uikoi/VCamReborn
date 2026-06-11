// VCSettingsUI.m - 设置面板实现
#import "VCSettingsUI.h"
#import "VCSettingsManager.h"
#import "VCNotifyRelay.h"

@implementation VCSettingsUI

+ (void)presentFromViewController:(UIViewController *)vc {
    VCSettingsUI *ui = [[VCSettingsUI alloc] init];
    ui.modalPresentationStyle = UIModalPresentationFormSheet;
    [vc presentViewController:ui animated:YES completion:nil];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor systemBackgroundColor];
    self.title = @"VCamReborn 设置";

    CGFloat y = 80, pad = 20, w = self.view.bounds.size.width - pad*2;
    VCSettingsManager *s = [VCSettingsManager shared];

    // 标题
    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(pad, y, w, 30)];
    title.text = @"🎬 VCamReborn 系统级虚拟相机";
    title.font = [UIFont boldSystemFontOfSize:18];
    title.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:title];
    y += 50;

    // 开关
    UISwitch *sw = [[UISwitch alloc] initWithFrame:CGRectMake(self.view.bounds.size.width-70, y, 51, 31)];
    sw.on = s.enabled;
    [sw addTarget:self action:@selector(toggleEnabled:) forControlEvents:UIControlEventValueChanged];
    [self.view addSubview:sw];

    UILabel *swLabel = [[UILabel alloc] initWithFrame:CGRectMake(pad, y, w-80, 30)];
    swLabel.text = @"启用虚拟相机";
    swLabel.font = [UIFont systemFontOfSize:16];
    [self.view addSubview:swLabel];
    y += 50;

    // 视频路径显示
    UILabel *pathLabel = [[UILabel alloc] initWithFrame:CGRectMake(pad, y, w, 40)];
    pathLabel.text = [NSString stringWithFormat:@"视频: %@", [s.mediaPath lastPathComponent] ?: @"未选择"];
    pathLabel.font = [UIFont systemFontOfSize:12];
    pathLabel.textColor = [UIColor secondaryLabelColor];
    pathLabel.numberOfLines = 2;
    [self.view addSubview:pathLabel];
    y += 50;

    // 选视频按钮
    UIButton *selBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    selBtn.frame = CGRectMake(pad, y, w, 44);
    [selBtn setTitle:@"📁 选择视频文件" forState:UIControlStateNormal];
    selBtn.backgroundColor = [UIColor systemGray6Color];
    selBtn.layer.cornerRadius = 8;
    [selBtn addTarget:self action:@selector(selectVideo) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:selBtn];
    y += 54;

    // 悬浮球
    UISwitch *fbSw = [[UISwitch alloc] initWithFrame:CGRectMake(self.view.bounds.size.width-70, y, 51, 31)];
    fbSw.on = s.floatingBallEnabled;
    [fbSw addTarget:self action:@selector(toggleBall:) forControlEvents:UIControlEventValueChanged];
    [self.view addSubview:fbSw];

    UILabel *fbLabel = [[UILabel alloc] initWithFrame:CGRectMake(pad, y, w-80, 30)];
    fbLabel.text = @"悬浮球";
    fbLabel.font = [UIFont systemFontOfSize:16];
    [self.view addSubview:fbLabel];
    y += 50;

    // 关闭按钮
    UIButton *closeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    closeBtn.frame = CGRectMake(pad, y, w, 44);
    [closeBtn setTitle:@"关闭" forState:UIControlStateNormal];
    closeBtn.backgroundColor = [UIColor systemGray6Color];
    closeBtn.layer.cornerRadius = 8;
    [closeBtn addTarget:self action:@selector(dismiss) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:closeBtn];
}

- (void)toggleEnabled:(UISwitch *)sw {
    VCSettingsManager *s = [VCSettingsManager shared];
    [s saveEnabled:sw.on type:s.sourceType path:s.mediaPath];
    [[VCNotifyRelay new] postSettingsChanged];
}

- (void)toggleBall:(UISwitch *)sw {
    VCSettingsManager *s = [VCSettingsManager shared];
    [s saveEnabled:s.enabled type:s.sourceType path:s.mediaPath];
    // Ball toggle saved separately via notifying
    [[VCNotifyRelay new] postSettingsChanged];
}

- (void)selectVideo {
    if (![UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypeSavedPhotosAlbum]) return;
    UIImagePickerController *p = [[UIImagePickerController alloc] init];
    p.sourceType = UIImagePickerControllerSourceTypeSavedPhotosAlbum;
    p.mediaTypes = @[@"public.movie"];
    [self presentViewController:p animated:YES completion:nil];
}

- (void)dismiss { [self dismissViewControllerAnimated:YES completion:nil]; }

@end
