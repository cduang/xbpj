TARGET := iphone:clang:latest:15.0
ARCHS := arm64 arm64e

include $(THEOS)/makefiles/common.mk

TWEAK_NAME := xbpj-preview
xbpj-preview_FILES := Tweak.x
xbpj-preview_CFLAGS := -fobjc-arc -Wno-deprecated-declarations
xbpj-preview_FRAMEWORKS := Foundation UIKit
xbpj-preview_LDFLAGS := -Wl,-no_compact_unwind

include $(THEOS_MAKE_PATH)/tweak.mk
