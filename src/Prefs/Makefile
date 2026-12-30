TARGET := iphone:clang:16.5:15.0
ARCHS = arm64 arm64e

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = SwallowPrefs

SwallowPrefs_FILES = GPRootListController.m GPHeaderView.m GPCells.m GPApps.m GPStats.m GPMini.m GPPlayer.m GPSharedFigure.m GPShared.c GPSharedEffect.c GPSharedMotion.c
SwallowPrefs_CFLAGS = -fobjc-arc
SwallowPrefs_FRAMEWORKS = UIKit QuartzCore
SwallowPrefs_PRIVATE_FRAMEWORKS = Preferences
SwallowPrefs_INSTALL_PATH = /Library/PreferenceBundles

include $(THEOS_MAKE_PATH)/bundle.mk
