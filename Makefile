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
# 关键：arm64e 上 clang 默认 ptrauth ABI v1，产出的 ObjC 元数据在这台
# iOS 17.0.2 + roothide 的组合上会被 dyld 加载时 SIGBUS（readClass 崩）。
# 实测 -fptrauth-abi-version=0 编出的 ObjC bundle 可以正常 dlopen。
NiceDock_CFLAGS = -fobjc-arc -fptrauth-abi-version=0                   -I$(THEOS_PROJECT_DIR)/Sources -Wno-objc-missing-super-calls
NiceDock_FRAMEWORKS = UIKit CoreGraphics QuartzCore
# 链接阶段也要带上，否则 clang 驱动默认 abi=1 会重新开启 chained fixups
# 必须走到链接命令行（clang 驱动）才生效：abi=0 时 ld 不再写 chained fixups
_THEOS_INTERNAL_LDFLAGS += -fptrauth-abi-version=0
NiceDock_PRIVATE_FRAMEWORKS = 

SUBPROJECTS += prefs

include $(THEOS_MAKE_PATH)/tweak.mk
include $(THEOS_MAKE_PATH)/aggregate.mk
