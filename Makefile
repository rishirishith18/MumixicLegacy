# Universal iOS 5.0+ (armv7 - iPod touch, iPhone, iPad) Build Makefile
# Usage:
#   make SDK=/tmp/iOS-SDKs/iPhoneOS12.4.sdk
#   make ipa SDK=/tmp/iOS-SDKs/iPhoneOS12.4.sdk

SDK ?= /tmp/iOS-SDKs/iPhoneOS12.4.sdk
CC := clang
LD := ld
APP_NAME := MumixicLegacy
IPA_NAME := MumixicLegacy-V1.0.0.ipa
BUILD_DIR := build
OBJ_DIR := $(BUILD_DIR)/objs
APP_BUNDLE := $(BUILD_DIR)/$(APP_NAME).app

M_SRCS := $(wildcard MumixicLegacy/*.m)
S_SRCS := $(wildcard MumixicLegacy/*.s)
OBJS := $(patsubst MumixicLegacy/%.m,$(OBJ_DIR)/%.o,$(M_SRCS)) $(patsubst MumixicLegacy/%.s,$(OBJ_DIR)/%.o,$(S_SRCS))

ARCH_FLAGS := -arch armv7 -miphoneos-version-min=5.0 -isysroot $(SDK)
OBJC_FLAGS := -fobjc-arc -O2 -Wall -Wno-deprecated-declarations -Wno-unused-parameter -Wno-nullability-completeness
FRAMEWORKS := -framework UIKit -framework Foundation -framework AVFoundation -framework CoreMedia -framework CoreGraphics -framework QuartzCore -framework MediaPlayer

all: $(APP_BUNDLE)/$(APP_NAME)

$(OBJ_DIR)/%.o: MumixicLegacy/%.m
	@mkdir -p $(OBJ_DIR)
	$(CC) -c $(ARCH_FLAGS) $(OBJC_FLAGS) $< -o $@

$(OBJ_DIR)/%.o: MumixicLegacy/%.s
	@mkdir -p $(OBJ_DIR)
	$(CC) -c $(ARCH_FLAGS) $< -o $@

$(APP_BUNDLE)/$(APP_NAME): $(OBJS) MumixicLegacy/Info.plist
	@mkdir -p $(APP_BUNDLE)
	$(LD) -arch armv7 -ios_version_min 5.0.0 -syslibroot $(SDK) -e start -ObjC $(FRAMEWORKS) -lSystem -lobjc $(OBJS) -o $(APP_BUNDLE)/$(APP_NAME)
	cp MumixicLegacy/Info.plist $(APP_BUNDLE)/Info.plist
	cp MumixicLegacy/Default*.png $(APP_BUNDLE)/
	cp MumixicLegacy/AppIcon*.png $(APP_BUNDLE)/
	codesign -f -s - $(APP_BUNDLE)

ipa: all
	@mkdir -p $(BUILD_DIR)/Payload
	cp -R $(APP_BUNDLE) $(BUILD_DIR)/Payload/
	cd $(BUILD_DIR) && zip -r ../$(IPA_NAME) Payload
	@echo "Built ad-hoc signed $(IPA_NAME)"

clean:
	rm -rf $(BUILD_DIR) $(IPA_NAME) MumixicLegacy-iOS9.ipa
