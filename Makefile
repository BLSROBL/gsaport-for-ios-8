export ARCHS = armv7 armv7s arm64
export TARGET = iphone:clang:latest:8.0

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = GSAPortSession
GSAPortSession_FILES = Tweak.xm
GSAPortSession_CFLAGS = -fobjc-arc

include $(THEOS_MAKE_PATH)/tweak.mk
