export TARGET = iphone:clang:latest:15.0
export ARCHS = arm64 arm64e
export DEBUG = 0
export FINALPACKAGE = 1

# --- rootless / roothide -----------------------------------------------
# roothide 使用独立 jbroot, 由 Theos 的 roothide scheme 自动处理路径前缀
export THEOS_PACKAGE_SCHEME = roothide

ifeq ($(THEOS_PACKAGE_SCHEME),roothide)
export PACKAGE_VERSION = 1.0.0
export PACKAGE_BUILDNAME = roothide
endif

INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = NiceDock
NiceDock_FILES = Tweak.xm \
                 Sources/NDSettings.m \
                 Sources/NDStore.m \
                 Sources/NDActions.m \
                 Sources/NDDockBar.m
NiceDock_CFLAGS = -fobjc-arc -I$(THEOS_PROJECT_DIR)/Sources -Wno-objc-missing-super-calls
NiceDock_FRAMEWORKS = UIKit CoreGraphics QuartzCore
NiceDock_PRIVATE_FRAMEWORKS = 

SUBPROJECTS += prefs

include $(THEOS_MAKE_PATH)/tweak.mk
include $(THEOS_MAKE_PATH)/aggregate.mk

after-install::
	install.exec "killall -9 SpringBoard"
