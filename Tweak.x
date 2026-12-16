// Objective-C, Theos Logos, arm64/arm64e iOS dylib
// Runtime preview-duration and mask hooks for the analyzed Flutter host.

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

static NSTimeInterval XBPJPreviewSeconds(void) {
    NSString *raw = NSProcessInfo.processInfo.environment[@"XBPJ_PREVIEW_SECONDS"];
    double value = raw.doubleValue;
    return value > 0.0 ? value : 86400.0;
}

static BOOL XBPJTraceEnabled(void) {
    return [NSProcessInfo.processInfo.environment[@"XBPJ_TRACE"] isEqualToString:@"1"];
}

static void XBPJTrace(NSString *message) {
    if (XBPJTraceEnabled()) NSLog(@"[xbpj] %@", message);
}

%hook NSTimer

+ (NSTimer *)scheduledTimerWithTimeInterval:(NSTimeInterval)interval
                                    target:(id)target
                                  selector:(SEL)selector
                                  userInfo:(id)userInfo
                                   repeats:(BOOL)repeats {
    NSString *name = NSStringFromSelector(selector).lowercaseString;
    if ([name containsString:@"preview"] || [name containsString:@"countdown"] ||
        [name containsString:@"expire"] || [name containsString:@"paytime"]) {
        XBPJTrace([NSString stringWithFormat:@"timer %@ %.3fs -> %.3fs", NSStringFromSelector(selector), interval, XBPJPreviewSeconds()]);
        interval = XBPJPreviewSeconds();
    }
    return %orig(interval, target, selector, userInfo, repeats);
}

%end

%hook UIViewController

- (void)viewDidAppear:(BOOL)animated {
    %orig;
    NSString *className = NSStringFromClass(self.class).lowercaseString;
    if ([className containsString:@"preview"] || [className containsString:@"pay"] ||
        [className containsString:@"video"] || [className containsString:@"call"]) {
        XBPJTrace([NSString stringWithFormat:@"appearance %@", NSStringFromClass(self.class)]);
    }
}

%end

%hook UIAlertController

+ (instancetype)alertControllerWithTitle:(NSString *)title
                                  message:(NSString *)message
                           preferredStyle:(UIAlertControllerStyle)preferredStyle {
    NSString *combined = [NSString stringWithFormat:@"%@ %@", title ?: @"", message ?: @""].lowercaseString;
    if ([combined containsString:@"预览结束"] || [combined containsString:@"预览倒计时"] ||
        [combined containsString:@"付费直播"] || [combined containsString:@"是否付费进入"]) {
        XBPJTrace([NSString stringWithFormat:@"suppressed alert: %@ / %@", title, message]);
        return nil;
    }
    return %orig;
}

%end

%ctor {
    XBPJTrace([NSString stringWithFormat:@"loaded; preview seconds=%.0f", XBPJPreviewSeconds()]);
}
