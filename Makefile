export TARGET = iphone:clang:latest:15.0

# roothide 设备上只装 arm64e：arm64 切片会被 arm64e 进程直接拒绝。
# 注意：本机 Theos 没有 roothide 打包模块（package scheme 不存在），
# 所以这里不设 THEOS_PACKAGE_SCHEME —— 路径前缀用 layout/ 里的目录结构默认值。
export ARCHS = arm64e
export DEBUG = 0
export FINALPACKAGE = 1
export PACKAGE_VERSION = 1.0.0

INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = NiceDock
NiceDock_FILES = Tweak.xm \
                 Sources/NDLog.m \
                 Sources/NDSettings.m \
                 Sources/NDStore.m \
                 Sources/NDActions.m \
                 Sources/NDDockBar.m
# 用官方 clang/ld（Xcode）出包；设备上的 clang16 + ld64 产出的 ObjC 镜像
# 会在 dyld 处理 __objc_classlist 时 SIGBUS，已实测排除所有编译开关，
# 属于该工具链本身的问题，不再在设备上编译。
NiceDock_CFLAGS = -fobjc-arc -I$(THEOS_PROJECT_DIR)/Sources -Wno-objc-missing-super-calls
NiceDock_FRAMEWORKS = UIKit CoreGraphics QuartzCore
NiceDock_PRIVATE_FRAMEWORKS = 

SUBPROJECTS += prefs

include $(THEOS_MAKE_PATH)/tweak.mk
include $(THEOS_MAKE_PATH)/aggregate.mk
