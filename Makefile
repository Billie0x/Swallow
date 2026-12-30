TARGET := iphone:clang:16.5:15.0
ARCHS = arm64 arm64e
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = Swallow

Swallow_FILES = src/Tweak.m src/GPSwitcher.m src/GPStage.m src/GPPill.m src/GPFigure.m src/GPPrefs.m src/GPShape.c src/GPEffect.c src/GPMotion.c
Swallow_CFLAGS = -fobjc-arc
Swallow_FRAMEWORKS = UIKit QuartzCore

include $(THEOS_MAKE_PATH)/tweak.mk

SUBPROJECTS += src/Prefs
include $(THEOS_MAKE_PATH)/aggregate.mk
