THEOS_DEVICE_IP = 192.168.1.100
ARCHS = arm64 arm64e
TARGET := iphone:clang:latest:14.0
include $(THEOS)/makefiles/common.mk

TWEAK_NAME = WeChatReuse
WeChatReuse_FILES = Tweak.xm $(wildcard src/*.xm)
WeChatReuse_CFLAGS = -fobjc-arc
WeChatReuse_FRAMEWORKS = UIKit Foundation

include $(THEOS_MAKE_PATH)/tweak.mk

after-install::
	install.exec "killall -9 WeChat"
