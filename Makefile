# VCamReborn - 系统级 iOS 虚拟摄像头 Tweak
# 参考: vcam-ios (EthanArbuckle) + VCam (lxxsoufahk) + TikTokVirtualCam (NathanJ60)
# 技术: mediaserverd BWNodeOutput hook + AVFoundation delegate 拦截 + 原地像素覆写

ARCHS = arm64 arm64e
TARGET = iphone:clang:latest:15.0
THEOS_PACKAGE_SCHEME = rootless

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = VCamReborn

VCamReborn_FILES = \
    Tweak.xm \
    VCMediaServerHook.m \
    VCCameraClientHook.m \
    VCVideoSource.m \
    VCFrameBuffer.m \
    VCImageLoader.m \
    VCVideoEnhancer.m \
    VCSettingsManager.m \
    VCFloatingBall.m \
    VCSettingsUI.m \
    VCNotifyRelay.m

VCamReborn_CFLAGS = -fobjc-arc
VCamReborn_FRAMEWORKS = \
    Foundation CoreFoundation UIKit \
    AVFoundation CoreMedia CoreVideo \
    VideoToolbox CoreImage Accelerate \
    Photos CoreGraphics ImageIO QuartzCore

VCamReborn_PRIVATE_FRAMEWORKS = MediaToolbox
VCamReborn_LIBRARIES = substrate
VCamReborn_INSTALL_TARGET_PROCESSES = mediaserverd SpringBoard

include $(THEOS_MAKE_PATH)/tweak.mk

after-install::
	install.exec "killall -9 mediaserverd; killall -9 SpringBoard"
