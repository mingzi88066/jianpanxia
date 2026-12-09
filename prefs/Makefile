export TARGET = iphone:clang:latest:15.0
export ARCHS = arm64e

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = NiceDockPrefs
NiceDockPrefs_FILES = NDPrefs.m $(THEOS_PROJECT_DIR)/Sources/NDLog.m $(THEOS_PROJECT_DIR)/Sources/NDSettings.m $(THEOS_PROJECT_DIR)/Sources/NDStore.m
NiceDockPrefs_INSTALL_PATH = /Library/PreferenceBundles
NiceDockPrefs_CFLAGS = -fobjc-arc -fptrauth-abi-version=0 -I$(THEOS_PROJECT_DIR)/Sources -Wno-objc-missing-super-calls
NiceDockPrefs_FRAMEWORKS = UIKit CoreGraphics
# 必须走到链接命令行（clang 驱动）才生效：abi=0 时 ld 不再写 chained fixups
_THEOS_INTERNAL_LDFLAGS += -fptrauth-abi-version=0
NiceDockPrefs_PRIVATE_FRAMEWORKS = Preferences
NiceDockPrefs_RESOURCE_FILES = icon.png icon@2x.png icon@3x.png

include $(THEOS_MAKE_PATH)/bundle.mk
