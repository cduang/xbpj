// Objective-C, arm64 iOS dylib, direct clang build
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <dispatch/dispatch.h>

static NSTimeInterval XBPJSeconds(void) {
    double v = [NSProcessInfo.processInfo.environment[@"XBPJ_PREVIEW_SECONDS"] doubleValue];
    return v > 0 ? v : 86400.0;
}

static BOOL XBPJMatch(NSString *s) {
    s = s.lowercaseString;
    return [s containsString:@"preview"] || [s containsString:@"countdown"] ||
           [s containsString:@"expire"] || [s containsString:@"paytime"];
}

static void (*XBPJOrigTimer)(id, SEL, NSTimeInterval, id, SEL, id, BOOL);
static void XBPJScheduledTimer(id self, SEL cmd, NSTimeInterval interval, id target, SEL selector, id info, BOOL repeats) {
    NSString *name = NSStringFromSelector(selector);
    if (XBPJMatch(name)) interval = XBPJSeconds();
    XBPJOrigTimer(self, cmd, interval, target, selector, info, repeats);
}

static id (*XBPJOrigAlert)(id, SEL, NSString *, NSString *, UIAlertControllerStyle);
static id XBPJAlert(id self, SEL cmd, NSString *title, NSString *message, UIAlertControllerStyle style) {
    NSString *text = [NSString stringWithFormat:@"%@ %@", title ?: @"", message ?: @""].lowercaseString;
    if ([text containsString:@"预览结束"] || [text containsString:@"预览倒计时"] ||
        [text containsString:@"付费直播"] || [text containsString:@"是否付费进入"]) return nil;
    return XBPJOrigAlert(self, cmd, title, message, style);
}

static void XBPJInstall(void) {
    Class timer = objc_getClass("NSTimer");
    Method tm = class_getClassMethod(timer, @selector(scheduledTimerWithTimeInterval:target:selector:userInfo:repeats:));
    if (tm) {
        XBPJOrigTimer = (void *)method_getImplementation(tm);
        method_setImplementation(tm, (IMP)XBPJScheduledTimer);
    }
    Class alert = objc_getClass("UIAlertController");
    Method am = class_getClassMethod(alert, @selector(alertControllerWithTitle:message:preferredStyle:));
    if (am) {
        XBPJOrigAlert = (void *)method_getImplementation(am);
        method_setImplementation(am, (IMP)XBPJAlert);
    }
}

__attribute__((constructor)) static void XBPJConstructor(void) {
    dispatch_async(dispatch_get_main_queue(), ^{ XBPJInstall(); });
}
