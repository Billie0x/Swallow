TARGET := iphone:clang:16.5:15.0
ARCHS = arm64 arm64e
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = Swallow

Swallow_FILES = src/Tweak.m src/GPSwitcher.m src/GPStage.m src/GPMouth.m src/GPSound.m src/GPColor.m src/GPPill.m src/GPFigure.m src/GPPrefs.m src/GPShape.c src/GPEffect.c src/GPMotion.c
Swallow_CFLAGS = -fobjc-arc
# The sounds are kept inside the binary. Read back in GPSound.m.
Swallow_LDFLAGS = $(foreach i,0 1 2 3 4 5 6 7 8 9 10 11 12,-Wl,-sectcreate,__TEXT,sound_$(i),assets/sound_$(i).wav)
Swallow_FRAMEWORKS = UIKit QuartzCore AudioToolbox

include $(THEOS_MAKE_PATH)/tweak.mk

SUBPROJECTS += src/Prefs
include $(THEOS_MAKE_PATH)/aggregate.mk
