// Objective-C, arm64 iOS dylib, direct Apple clang build
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>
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

static BOOL XBPJCaptureEnabled(void) {
    NSString *value = NSProcessInfo.processInfo.environment[@"XBPJ_CAPTURE"];
    return [value isEqualToString:@"1"];
}

static NSMutableArray<NSString *> *XBPJLogLines(void) {
    static NSMutableArray<NSString *> *lines;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ lines = [NSMutableArray array]; });
    return lines;
}

static void XBPJLogLine(NSString *line) {
    dispatch_async(dispatch_get_main_queue(), ^{
        NSMutableArray *lines = XBPJLogLines();
        NSString *entry = [NSString stringWithFormat:@"%@  %@", [NSDate date], line];
        [lines addObject:entry];
        if (lines.count > 200) [lines removeObjectAtIndex:0];
        [[NSNotificationCenter defaultCenter] postNotificationName:@"XBPJLogUpdated" object:nil];
    });
}

static BOOL XBPJTimerSelector(SEL selector) {
    NSString *name = NSStringFromSelector(selector).lowercaseString;
    return [name containsString:@"preview"] || [name containsString:@"countdown"] ||
           [name containsString:@"expire"] || [name containsString:@"paytime"];
}

static BOOL XBPJInstallLogButton(void);
static void XBPXShowDiagnosticWhenReady(void);

static UIViewController *XBPJTopController(UIViewController *root) {
    UIViewController *current = root;
    while (current.presentedViewController) current = current.presentedViewController;
    if ([current isKindOfClass:UINavigationController.class])
        return XBPJTopController(((UINavigationController *)current).visibleViewController);
    if ([current isKindOfClass:UITabBarController.class])
        return XBPJTopController(((UITabBarController *)current).selectedViewController);
    return current;
}

static void XBPXShowDiagnosticWhenReady(void) {
    if (!XBPJDiagnosticEnabled()) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (!XBPJInstallLogButton()) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ XBPXShowDiagnosticWhenReady(); });
            return;
        }
        XBPJLogLine(@"diagnostic UI ready");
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

@interface XBPJLogButtonTarget : NSObject
+ (instancetype)shared;
- (void)open:(UIButton *)sender;
@end

static BOOL XBPJInstallLogButton(void) {
    if (!XBPJDiagnosticEnabled()) return NO;
    UIWindow *window = nil;
    for (UIWindowScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (scene.activationState != UISceneActivationStateForegroundActive) continue;
        for (UIWindow *candidate in scene.windows) if (candidate.isKeyWindow) { window = candidate; break; }
        if (window) break;
    }
    if (!window) return NO;
    if ([window viewWithTag:0x5842504A]) return YES;
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.tag = 0x5842504A;
    button.frame = CGRectMake(window.bounds.size.width - 64, 48, 52, 36);
    button.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleBottomMargin;
    button.backgroundColor = [UIColor colorWithRed:0.95 green:0.20 blue:0.35 alpha:0.92];
    [button setTitle:@"XBPJ" forState:UIControlStateNormal];
    [button setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    button.layer.cornerRadius = 8;
    [button addTarget:[XBPJLogButtonTarget shared] action:@selector(open:) forControlEvents:UIControlEventTouchUpInside];
    [window addSubview:button];
    XBPJLogLine([NSString stringWithFormat:@"diagnostic button installed on %@", window]);
    return YES;
}

@implementation XBPJLogButtonTarget
+ (instancetype)shared { static id value; static dispatch_once_t once; dispatch_once(&once, ^{ value = [self new]; }); return value; }
- (void)open:(UIButton *)sender {
    UIViewController *root = XBPJTopController(sender.window.rootViewController);
    if (!root) return;
    NSString *text = [XBPJLogLines() componentsJoinedByString:@"\n"];
    UIViewController *panel = [UIViewController new];
    panel.modalPresentationStyle = UIModalPresentationPageSheet;
    panel.view.backgroundColor = UIColor.systemBackgroundColor;
    UITextView *view = [[UITextView alloc] initWithFrame:CGRectMake(0, 0, 0, 0)];
    view.translatesAutoresizingMaskIntoConstraints = NO;
    view.text = text.length ? text : @"暂无日志";
    view.editable = NO;
    view.font = [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightRegular];
    [panel.view addSubview:view];
    UIButton *copy = [UIButton buttonWithType:UIButtonTypeSystem];
    copy.translatesAutoresizingMaskIntoConstraints = NO;
    [copy setTitle:@"复制全部日志" forState:UIControlStateNormal];
    [copy addAction:[UIAction actionWithHandler:^(__unused UIAction *action) {
        UIPasteboard.generalPasteboard.string = text;
        [panel dismissViewControllerAnimated:YES completion:nil];
    }] forControlEvents:UIControlEventTouchUpInside];
    [panel.view addSubview:copy];
    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    close.translatesAutoresizingMaskIntoConstraints = NO;
    [close setTitle:@"关闭" forState:UIControlStateNormal];
    [close addAction:[UIAction actionWithHandler:^(__unused UIAction *action) {
        [panel dismissViewControllerAnimated:YES completion:nil];
    }] forControlEvents:UIControlEventTouchUpInside];
    [panel.view addSubview:close];
    UILayoutGuide *safe = panel.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [view.topAnchor constraintEqualToAnchor:safe.topAnchor constant:12],
        [view.leadingAnchor constraintEqualToAnchor:panel.view.leadingAnchor constant:12],
        [view.trailingAnchor constraintEqualToAnchor:panel.view.trailingAnchor constant:-12],
        [view.bottomAnchor constraintEqualToAnchor:copy.topAnchor constant:-12],
        [copy.leadingAnchor constraintEqualToAnchor:panel.view.leadingAnchor constant:24],
        [copy.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-12],
        [copy.widthAnchor constraintEqualToConstant:150],
        [copy.heightAnchor constraintEqualToConstant:44],
        [close.trailingAnchor constraintEqualToAnchor:panel.view.trailingAnchor constant:-24],
        [close.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-12],
        [close.widthAnchor constraintEqualToConstant:100],
        [close.heightAnchor constraintEqualToConstant:44]
    ]];
    [root presentViewController:panel animated:YES completion:nil];
}
@end

// Correct class-method signature: NSTimer * return value is required.
typedef NSTimer *(*XBPJTimerIMP)(id, SEL, NSTimeInterval, id, SEL, id, BOOL);
static XBPJTimerIMP XBPJOriginalTimer;
static NSTimer *XBPJScheduledTimer(id self, SEL cmd, NSTimeInterval interval, id target, SEL selector, id info, BOOL repeats) {
    if (XBPJTimerSelector(selector)) {
        XBPJLogLine([NSString stringWithFormat:@"NSTimer %@ %.2f -> %.2f", NSStringFromSelector(selector), interval, XBPJSeconds()]);
        interval = XBPJSeconds();
    }
    return XBPJOriginalTimer(self, cmd, interval, target, selector, info, repeats);
}

typedef BOOL (*XBPJCapturedIMP)(id, SEL);
static XBPJCapturedIMP XBPJOriginalCaptured;
static BOOL XBPJCaptured(id self, SEL cmd) {
    if (XBPJCaptureEnabled()) {
        XBPJLogLine(@"UIScreen.isCaptured -> NO");
        return NO;
    }
    return XBPJOriginalCaptured(self, cmd);
}

static void XBPJSnapshotProbe(UIApplication *application) {
    if (!XBPJCaptureEnabled()) return;
    NSMutableArray<UIWindow *> *allWindows = [NSMutableArray array];
    for (UIWindowScene *scene in application.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        [allWindows addObjectsFromArray:scene.windows];
    }
    NSUInteger windows = allWindows.count;
    NSUInteger hidden = 0;
    NSUInteger secure = 0;
    for (UIWindow *window in allWindows) {
        if (window.hidden || window.alpha < 0.01) hidden++;
        NSMutableArray *stack = [NSMutableArray arrayWithObject:window];
        while (stack.count) {
            UIView *view = stack.lastObject;
            [stack removeLastObject];
            if ([view isKindOfClass:UITextField.class] && ((UITextField *)view).isSecureTextEntry) {
                secure++;
                ((UITextField *)view).secureTextEntry = NO;
            }
            [stack addObjectsFromArray:view.subviews];
        }
    }
    XBPJLogLine([NSString stringWithFormat:@"willResignActive windows=%lu hidden=%lu secureFields=%lu", (unsigned long)windows, (unsigned long)hidden, (unsigned long)secure]);
}

static void XBPJInstallCaptureHook(void) {
    if (!XBPJCaptureEnabled()) return;
    Method method = class_getInstanceMethod(UIScreen.class, @selector(isCaptured));
    if (method) {
        XBPJOriginalCaptured = (XBPJCapturedIMP)method_getImplementation(method);
        method_setImplementation(method, (IMP)XBPJCaptured);
    }
    [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationWillResignActiveNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(__unused NSNotification *note) {
        XBPJSnapshotProbe(UIApplication.sharedApplication);
    }];
    [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(__unused NSNotification *note) {
        XBPJLogLine(@"didBecomeActive");
    }];
    XBPJLogLine(@"capture and app-switcher probe installed");
}

typedef id (*XBPJChannelInitIMP)(id, SEL, NSString *, id, id);
static XBPJChannelInitIMP XBPJOriginalChannelInit;
static id XBPJChannelInit(id self, SEL cmd, NSString *name, id messenger, id codec) {
    XBPJLogLine([NSString stringWithFormat:@"Flutter channel init: %@", name ?: @"<nil>"]);
    return XBPJOriginalChannelInit(self, cmd, name, messenger, codec);
}

typedef void (*XBPJInvokeIMP)(id, SEL, NSString *, id, id);
static XBPJInvokeIMP XBPJOriginalInvoke;
static BOOL XBPJRelevantText(NSString *text) {
    NSString *value = text.lowercaseString;
    for (NSString *needle in @[@"preview", @"video", @"room", @"pay", @"payment", @"token", @"expire", @"duration", @"agora", @"rtc", @"live", @"stream", @"guest", @"visitor"]) {
        if ([value containsString:needle]) return YES;
    }
    return NO;
}

static id XBPJFindValue(id object, NSString *key, NSUInteger depth) {
    if (!object || depth > 5) return nil;
    if ([object isKindOfClass:NSDictionary.class]) {
        NSDictionary *dict = object;
        id value = dict[key];
        if (value) return value;
        for (id child in dict.allValues) {
            value = XBPJFindValue(child, key, depth + 1);
            if (value) return value;
        }
    } else if ([object isKindOfClass:NSArray.class]) {
        for (id child in (NSArray *)object) {
            id value = XBPJFindValue(child, key, depth + 1);
            if (value) return value;
        }
    }
    return nil;
}

static NSString *XBPJWebRequestSummary(id arguments) {
    id request = XBPJFindValue(arguments, @"request", 0) ?: arguments;
    id url = XBPJFindValue(request, @"url", 0);
    id mainURL = XBPJFindValue(request, @"mainDocumentURL", 0);
    id method = XBPJFindValue(request, @"method", 0);
    if (!url && !mainURL) return @"";
    return [NSString stringWithFormat:@"url=%@ main=%@ method=%@", url ?: @"<nil>", mainURL ?: @"<nil>", method ?: @"<nil>"];
}

static NSString *XBPJWebSnippet(NSString *text) {
    if (!text.length) return @"";
    NSArray<NSString *> *needles = @[@"http", @"https", @"fetch(", @"XMLHttpRequest", @"/api/", @"/room", @"/video", @"/pay", @"token", @"preview", @"duration", @"expire", @"live", @"stream", @"rtmp", @"hls", @"m3u8", @"flv"];
    NSMutableArray *hits = [NSMutableArray array];
    NSString *lower = text.lowercaseString;
    for (NSString *needle in needles) {
        NSRange range = [lower rangeOfString:needle.lowercaseString];
        if (range.location != NSNotFound) {
            NSUInteger start = range.location > 180 ? range.location - 180 : 0;
            NSUInteger length = MIN((NSUInteger)360, text.length - start);
            [hits addObject:[text substringWithRange:NSMakeRange(start, length)]];
        }
    }
    return hits.count ? [hits componentsJoinedByString:@"\n---\n"] : @"";
}

static void XBPJInvoke(id self, SEL cmd, NSString *method, id arguments, id callback) {
    NSString *summary = [NSString stringWithFormat:@"%@ %@", method ?: @"<nil>", arguments ?: @"<nil>"];
    NSString *snippet = XBPJWebSnippet(summary);
    NSString *request = XBPJWebRequestSummary(arguments);
    if ([method isEqualToString:@"evaluateJavascript"] || request.length || snippet.length) {
        NSString *detail = request.length ? request : (snippet.length ? snippet : @"no URL/business marker");
        XBPJLogLine([NSString stringWithFormat:@"Flutter WebView %@: %@", method ?: @"<nil>", detail]);
    }
    XBPJOriginalInvoke(self, cmd, method, arguments, callback);
}

typedef void (*XBPJSetHandlerIMP)(id, SEL, id);
static XBPJSetHandlerIMP XBPJOriginalSetHandler;
static void XBPJSetHandler(id self, SEL cmd, id handler) {
    if (!handler) {
        XBPJOriginalSetHandler(self, cmd, handler);
        return;
    }
    id wrapped = ^(id call, id result) {
        NSString *method = [call valueForKey:@"method"];
        id arguments = [call valueForKey:@"arguments"];
        NSString *summary = [NSString stringWithFormat:@"%@ %@", method ?: @"<nil>", arguments ?: @"<nil>"];
        if (XBPJRelevantText(summary)) XBPJLogLine([NSString stringWithFormat:@"Flutter Dart->native: %@", summary]);
        ((void (^)(id, id))handler)(call, result);
    };
    XBPJOriginalSetHandler(self, cmd, wrapped);
}

typedef WKNavigation *(*XBPJLoadRequestIMP)(id, SEL, NSURLRequest *);
static XBPJLoadRequestIMP XBPJOriginalLoadRequest;
static WKNavigation *XBPJLoadRequest(id self, SEL cmd, NSURLRequest *request) {
    XBPJLogLine([NSString stringWithFormat:@"WKWebView loadRequest url=%@ method=%@", request.URL.absoluteString ?: @"<nil>", request.HTTPMethod ?: @"<nil>"]);
    return XBPJOriginalLoadRequest(self, cmd, request);
}

static void XBPJInstallWebViewHook(void) {
    Method method = class_getInstanceMethod(WKWebView.class, @selector(loadRequest:));
    if (!method || XBPJOriginalLoadRequest) return;
    XBPJOriginalLoadRequest = (XBPJLoadRequestIMP)method_getImplementation(method);
    method_setImplementation(method, (IMP)XBPJLoadRequest);
    XBPJLogLine(@"WKWebView loadRequest hook installed");
}

static void XBPJInstallFlutterChannelHooks(void) {
    Class channel = objc_getClass("FlutterMethodChannel");
    if (!channel) {
        XBPJLogLine(@"FlutterMethodChannel class not loaded");
        return;
    }
    Method initMethod = class_getInstanceMethod(channel, @selector(initWithName:binaryMessenger:codec:));
    if (initMethod && !XBPJOriginalChannelInit) {
        XBPJOriginalChannelInit = (XBPJChannelInitIMP)method_getImplementation(initMethod);
        method_setImplementation(initMethod, (IMP)XBPJChannelInit);
        XBPJLogLine(@"FlutterMethodChannel init hook installed");
    }
    Method setHandler = class_getInstanceMethod(channel, @selector(setMethodCallHandler:));
    if (setHandler && !XBPJOriginalSetHandler) {
        XBPJOriginalSetHandler = (XBPJSetHandlerIMP)method_getImplementation(setHandler);
        method_setImplementation(setHandler, (IMP)XBPJSetHandler);
        XBPJLogLine(@"FlutterMethodChannel handler hook installed");
    }
    Method invokeMethod = class_getInstanceMethod(channel, @selector(invokeMethod:arguments:result:));
    if (invokeMethod && !XBPJOriginalInvoke) {
        XBPJOriginalInvoke = (XBPJInvokeIMP)method_getImplementation(invokeMethod);
        method_setImplementation(invokeMethod, (IMP)XBPJInvoke);
        XBPJLogLine(@"FlutterMethodChannel invoke hook installed");
    }
}

static void XBPJScanAgoraMethods(void) {
    NSArray<NSString *> *prefixes = @[@"AgoraRtc", @"AgoraMedia", @"AgoraVideo", @"AgoraAudio"];
    unsigned int classCount = 0;
    Class *classes = objc_copyClassList(&classCount);
    NSUInteger hits = 0;
    for (unsigned int i = 0; i < classCount; i++) {
        NSString *className = NSStringFromClass(classes[i]);
        BOOL relevantClass = NO;
        for (NSString *prefix in prefixes) if ([className hasPrefix:prefix]) { relevantClass = YES; break; }
        if (!relevantClass) continue;
        unsigned int methodCount = 0;
        Method *methods = class_copyMethodList(classes[i], &methodCount);
        for (unsigned int j = 0; j < methodCount; j++) {
            SEL selector = method_getName(methods[j]);
            NSString *name = NSStringFromSelector(selector).lowercaseString;
            if ([name containsString:@"join"] || [name containsString:@"leave"] || [name containsString:@"token"] ||
                [name containsString:@"channel"] || [name containsString:@"preview"] || [name containsString:@"stream"] ||
                [name containsString:@"publish"] || [name containsString:@"play"]) {
                XBPJLogLine([NSString stringWithFormat:@"Agora method %@ %@", className, NSStringFromSelector(selector)]);
                hits++;
                if (hits >= 120) break;
            }
        }
        free(methods);
        if (hits >= 120) break;
    }
    free(classes);
    XBPJLogLine([NSString stringWithFormat:@"Agora method scan complete hits=%lu", (unsigned long)hits]);
}

static void XBPJInstallTimerHook(void) {
    Method method = class_getClassMethod(NSTimer.class, @selector(scheduledTimerWithTimeInterval:target:selector:userInfo:repeats:));
    if (!method) return;
    XBPJOriginalTimer = (XBPJTimerIMP)method_getImplementation(method);
    method_setImplementation(method, (IMP)XBPJScheduledTimer);
}

__attribute__((constructor)) static void XBPJConstructor(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        XBPJInstallCaptureHook();
        XBPJInstallFlutterChannelHooks();
        XBPJInstallWebViewHook();
        XBPJScanAgoraMethods();
        XBPJInstallTimerHook();
        XBPXShowDiagnosticWhenReady();
    });
}
