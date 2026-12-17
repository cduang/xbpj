// Objective-C, arm64 iOS dylib, direct Apple clang build
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <dispatch/dispatch.h>

static NSTimeInterval XBPJSeconds(void) {
    double value = [NSProcessInfo.processInfo.environment[@"XBPJ_PREVIEW_SECONDS"] doubleValue];
    return value > 0.0 ? value : 86400.0;
}

static BOOL XBPJDiagnosticEnabled(void) {
    NSString *value = NSProcessInfo.processInfo.environment[@"XBPJ_DIAGNOSTIC"];
    return value == nil || ![value isEqualToString:@"0"];
}

static BOOL XBPJTimerSelector(SEL selector) {
    NSString *name = NSStringFromSelector(selector).lowercaseString;
    return [name containsString:@"preview"] || [name containsString:@"countdown"] ||
           [name containsString:@"expire"] || [name containsString:@"paytime"];
}

static UIViewController *XBPJTopController(UIViewController *root) {
    UIViewController *current = root;
    while (current.presentedViewController) current = current.presentedViewController;
    if ([current isKindOfClass:UINavigationController.class])
        return XBPJTopController(((UINavigationController *)current).visibleViewController);
    if ([current isKindOfClass:UITabBarController.class])
        return XBPJTopController(((UITabBarController *)current).selectedViewController);
    return current;
}

static void XBPJShowDiagnostic(void) {
    if (!XBPJDiagnosticEnabled()) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIWindow *window = nil;
        for (UIWindowScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (scene.activationState != UISceneActivationStateForegroundActive) continue;
            for (UIWindow *candidate in scene.windows) {
                if (candidate.isKeyWindow) { window = candidate; break; }
            }
            if (window) break;
        }
        UIViewController *root = XBPJTopController(window.rootViewController);
        if (!root) return;
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"XBPJ 插件已加载"
            message:[NSString stringWithFormat:@"预览时长覆盖值：%.0f 秒\nFlutter AOT 诊断模式", XBPJSeconds()]
            preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDefault handler:nil]];
        [root presentViewController:alert animated:YES completion:nil];
    });
}

// Correct class-method signature: NSTimer * return value is required.
typedef NSTimer *(*XBPJTimerIMP)(id, SEL, NSTimeInterval, id, SEL, id, BOOL);
static XBPJTimerIMP XBPJOriginalTimer;
static NSTimer *XBPJScheduledTimer(id self, SEL cmd, NSTimeInterval interval, id target, SEL selector, id info, BOOL repeats) {
    if (XBPJTimerSelector(selector)) interval = XBPJSeconds();
    return XBPJOriginalTimer(self, cmd, interval, target, selector, info, repeats);
}

static void XBPJInstallTimerHook(void) {
    Method method = class_getClassMethod(NSTimer.class, @selector(scheduledTimerWithTimeInterval:target:selector:userInfo:repeats:));
    if (!method) return;
    XBPJOriginalTimer = (XBPJTimerIMP)method_getImplementation(method);
    method_setImplementation(method, (IMP)XBPJScheduledTimer);
}

__attribute__((constructor)) static void XBPJConstructor(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        XBPJInstallTimerHook();
        XBPJShowDiagnostic();
    });
}
