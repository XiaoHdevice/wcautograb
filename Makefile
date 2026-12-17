ARCHS = arm64 arm64e
TARGET = iphone:clang:latest:15.0
THEOS_PACKAGE_SCHEME = rootless
include $(THEOS)/makefiles/common.mk

TWEAK_NAME = WCAutoGrab
WCAutoGrab_FILES = Tweak.xm
WCAutoGrab_CFLAGS = -fobjc-arc
WCAutoGrab_FRAMEWORKS = Foundation UIKit
include $(THEOS_MAKE_PATH)/tweak.mk

after-install::
	install.exec "killall -9 WeChat"