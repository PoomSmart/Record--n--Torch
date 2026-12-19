#import "Header.h"
#import <PSHeader/CameraApp/CAMChromeConfigurator.h>
#import <PSHeader/CameraApp/CAMViewfinderViewController.h>
#import <PSHeader/CameraMacros.h>
#import <libundirect/libundirect_dynamic.h>
#import <version.h>

#define ChromeElementTopBar 45
#define ChromePlacementTopBar 0

BOOL isFlashIndicator = NO;
BOOL showTorchWhileRecording = NO;

%group ChromeSwift

%hookf(__attribute__((swiftcall)) BOOL, ChromeViewModel_isElementHidden, NSInteger element, NSInteger placement, __attribute__((swift_context)) void *self) {
    if (showTorchWhileRecording && element == ChromeElementTopBar && placement == ChromePlacementTopBar)
        return NO;
    return %orig;
}

%hookf(__attribute__((swiftcall)) BOOL, ChromeViewModel_shouldShowActiveTopBar, __attribute__((swift_context)) void *self) {
    return showTorchWhileRecording ? YES : %orig;
}

%hook CAMElapsedTimeView

- (void)setCenter:(CGPoint)center {
    if (showTorchWhileRecording)
        center.y += 40;
    %orig(center);
}

%end

%hook CAMChromeConfigurator

- (void)setVideoRecordingState:(NSInteger)state {
    CAMCaptureGraphConfiguration *configuration = self.captureGraphConfiguration;
    showTorchWhileRecording = state != 0 && [self isTorchSupported] && checkModeAndDevice(configuration.mode, configuration.device);
    %orig;
}

%end

%end

%hook CAMViewfinderViewController

- (BOOL)_startCapturingVideoWithRequest:(id)arg1 {
    BOOL result = %orig;
    if ([self respondsToSelector:@selector(_flashButton)] && checkModeAndDevice(self._currentMode, self._currentDevice))
        self._flashButton.allowsAutomaticFlash = NO;
    return result;
}

- (BOOL)_shouldShowIndicatorOfType:(NSUInteger)type forGraphConfiguration:(CAMCaptureGraphConfiguration *)configuration {
    return type == 0 && checkModeAndDevice(configuration.mode, configuration.device) && ([self._captureController isCapturingVideo] || [self._captureController isCapturingTimelapse]) ? YES : %orig;
}

- (BOOL)_shouldHideFlashButtonForGraphConfiguration:(CAMCaptureGraphConfiguration *)configuration {
    return checkModeAndDevice(configuration.mode, configuration.device) && [self._captureController isCapturingVideo] ? NO : %orig;
}

- (void)_updateTopBarStyleForGraphConfiguration:(CAMCaptureGraphConfiguration *)configuration capturing:(BOOL)capturing animated:(BOOL)animated {
    %orig(configuration, isBackCamera(configuration.device) ? NO : capturing, animated);
}

- (void)_handleFlashIndicator {
    isFlashIndicator = YES;
    %orig;
    isFlashIndicator = NO;
}

- (void)_handleUserChangedToFlashMode:(NSInteger)flashMode {
    %orig(flashMode == 2 && isFlashIndicator ? 1 : flashMode);
}

- (void)_updateTorchModeOnControllerForMode:(NSInteger)mode {
    isFlashIndicator = YES;
    %orig;
    isFlashIndicator = NO;
}

%end

%hook CUCaptureController

- (BOOL)isCapturingVideo {
    return isFlashIndicator ? NO : %orig;
}

%end

%ctor {
    openCamera10();
    if (IS_IOS_OR_NEWER(iOS_27_0)) {
        // ChromeViewModel.isElementHidden(_:placement:)
        unsigned char isElementHiddenSig[] = { 0xF7, 0x03, 0x01, 0xAA, 0xF8, 0x03, 0x00, 0xAA, 0x1F, 0xB4, 0x00, 0xF1 };
        // ChromeViewModel.shouldShowActiveTopBar
        unsigned char shouldShowActiveTopBarSig[] = { 0x68, 0x82, 0x47, 0x39, 0x08, 0x01, 0x00, 0x36, 0x08, 0x00, 0x80, 0x52, 0x00, 0x01, 0x00, 0x12 };
        // Seek back to the first byte of pacibsp (7f 23 03 d5).
        void *isElementHidden = libundirect_find_with_options(@"CameraUI", isElementHiddenSig, sizeof(isElementHiddenSig), 0x7F, 0x100, 0);
        void *shouldShowActiveTopBar = libundirect_find_with_options(@"CameraUI", shouldShowActiveTopBarSig, sizeof(shouldShowActiveTopBarSig), 0x7F, 0x100, 0);
        if (isElementHidden && shouldShowActiveTopBar)
            %init(ChromeSwift, ChromeViewModel_isElementHidden = isElementHidden, ChromeViewModel_shouldShowActiveTopBar = shouldShowActiveTopBar);
    }
    %init;
}
