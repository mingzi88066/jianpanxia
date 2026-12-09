//
//  Tweak.xm
//  NiceDock
//
//  注入点：
//    * com.apple.UIKit   —— 键盘所在进程（绝大多数 App 都会加载）
//    * com.apple.springboard
//
//  核心思路（与原版一致）：
//    UIKit 在键盘底部有一层 UIKeyboardDockView（iPhone X 及以上机型的
//    底部安全区/听写&地球按钮容器）。原版 hook 它的 -initWithFrame:，
//    在 %orig 之后把自己的 UICollectionView 塞进去，并把系统自带的
//    地球/听写按钮隐藏掉，于是这一条 Dock 就被“接管”成自定义快捷键栏。
//

#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "NDCommon.h"
#import "NDActions.h"
#import "NDStore.h"
#import "NDDockBar.h"

#pragma mark - 私有类声明

@interface UIKeyboardDockView : UIView
@end

@interface UIKeyboardDockItem : UIView
@end

#pragma mark - 剪贴板捕获

static BOOL NDIsExcludedApp(NSString *bid) {
    if (!bid.length) return NO;
    NSArray *ex = [NDSettings shared].exceptApps;
    for (id v in ex) {
        if ([v isKindOfClass:[NSString class]] && [v isEqualToString:bid]) return YES;
        if ([v isKindOfClass:[NSDictionary class]] && [v[@"bundleid"] isEqualToString:bid]) return YES;
    }
    return NO;
}

static void NDRecordPasteboardChange(NSString *text) {
    if (![NDSettings shared].watchClipboard) return;
    if (![text isKindOfClass:[NSString class]] || text.length == 0) return;
    NSString *bid = [[NSBundle mainBundle] bundleIdentifier] ?: @"";
    if (NDIsExcludedApp(bid)) return;
    [[NDStore shared] addHistoryText:text app:bid];
}

#pragma mark - 设置变更监听

static void NDPreferencesChanged(CFNotificationCenterRef center, void *observer, CFStringRef name,
                                 const void *object, CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NDSettings shared] reload];
        [[NDStore shared] reloadGroups];
        [[NSNotificationCenter defaultCenter] postNotificationName:@"NDSettingsChanged" object:nil];
        [[NDDockManager shared] attachIfNeeded];
        [[NDDockManager shared] relayout];
    });
}

#pragma mark - 键盘 Dock

%hook UIKeyboardDockView

- (instancetype)initWithFrame:(CGRect)frame {
    self = %orig;
    NDLog(@"hook UIKeyboardDockView -initWithFrame: %@", NSStringFromCGRect(frame));
    if (self) {
        @try {
            [[NDDockManager shared] attachToDockView:self];
        } @catch (NSException *e) {}
    }
    return self;
}

- (void)layoutSubviews {
    %orig;
    {
        static NSTimeInterval lastL = 0;
        NSTimeInterval nowL = [NSDate timeIntervalSinceReferenceDate];
        if (nowL - lastL > 1.0) {
            lastL = nowL;
            NDLog(@"hook UIKeyboardDockView layout bounds=%@ subs=%lu",
                  NSStringFromCGRect(self.bounds), (unsigned long)self.subviews.count);
        }
    }
    @try {
        [[NDDockManager shared] relayout];
        if ([NDSettings shared].hideEarthMic) [[NDDockManager shared] hideSystemDockItems:self];
    } @catch (NSException *e) {}
}

// ---- 隐藏系统自带的地球 / 听写按钮 ----
- (void)setLeftDockItem:(id)item {
    %orig;
    if ([NDSettings shared].hideEarthMic && [item isKindOfClass:[UIView class]])
        ((UIView *)item).hidden = YES;
}

- (void)setRightDockItem:(id)item {
    %orig;
    if ([NDSettings shared].hideEarthMic && [item isKindOfClass:[UIView class]])
        ((UIView *)item).hidden = YES;
}

- (void)setCenterDockItem:(id)item {
    %orig;
    if ([NDSettings shared].hideEarthMic && [item isKindOfClass:[UIView class]])
        ((UIView *)item).hidden = YES;
}

// 听写按钮（部分系统版本放在 dock 内）
- (void)addSubview:(UIView *)view {
    %orig;
    if ([NDSettings shared].hideDictationPad) {
        NSString *cn = NSStringFromClass([view class]);
        if ([cn containsString:@"DockItem"] && [cn.lowercaseString containsString:@"dictat"])
            view.hidden = YES;
    }
}

%end

#pragma mark - 剪贴板监听（App 内复制）

%hook UIPasteboard

- (void)setString:(NSString *)string {
    %orig;
    @try { NDRecordPasteboardChange(string); } @catch (NSException *e) {}
}

- (void)setItems:(NSArray *)items {
    %orig;
    @try {
        NSMutableString *ms = [NSMutableString string];
        for (id it in items) {
            if ([it isKindOfClass:[NSString class]]) [ms appendString:it];
            else if ([it isKindOfClass:[NSDictionary class]]) {
                NSString *s = it[@"public.utf8-plain-text"];
                if ([s isKindOfClass:[NSString class]]) [ms appendString:s];
            }
        }
        NDRecordPasteboardChange(ms);
    } @catch (NSException *e) {}
}

- (void)setData:(NSData *)data forPasteboardType:(NSString *)type {
    %orig;
    @try {
        if ([type isEqualToString:@"public.utf8-plain-text"]) {
            NSString *s = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
            NDRecordPasteboardChange(s);
        }
    } @catch (NSException *e) {}
}

- (void)setValue:(id)value forPasteboardType:(NSString *)type {
    %orig;
    @try {
        if ([value isKindOfClass:[NSString class]]) NDRecordPasteboardChange(value);
    } @catch (NSException *e) {}
}

%end


#pragma mark - 自检诊断（一次性：列出键盘相关类 + 打印键盘视图树）

static NSString *NDViewTree(UIView *v, int depth, int maxDepth) {
    NSMutableString *ms = [NSMutableString string];
    for (int i = 0; i < depth; i++) [ms appendString:@"  "];
    [ms appendFormat:@"%@ %@ hidden=%d subs=%lu\n",
        NSStringFromClass([v class]), NSStringFromCGRect(v.frame),
        (int)v.hidden, (unsigned long)v.subviews.count];
    if (depth >= maxDepth) return ms;
    for (UIView *k in v.subviews) [ms appendString:NDViewTree(k, depth + 1, maxDepth)];
    return ms;
}

static void NDDiagnoseKeyboard(NSString *reason) {
    // 1) 列出所有已加载的、名字里带 Keyboard 且与 dock/collection 相关的类
    int n = objc_getClassList(NULL, 0);
    if (n > 0) {
        Class *all = (Class *)malloc(sizeof(Class) * n);
        n = objc_getClassList(all, n);
        NSMutableString *ms = [NSMutableString string];
        for (int i = 0; i < n; i++) {
            const char *nm = class_getName(all[i]);
            if (!nm || !strstr(nm, "eyboard")) continue;
            if (strstr(nm, "Dock") || strstr(nm, "Collection") || strstr(nm, "Toolbar") ||
                strstr(nm, "Candidate") || strstr(nm, "InputMode") || strstr(nm, "Accessory")) {
                [ms appendFormat:@"%s ", nm];
            }
        }
        free(all);
        NDLog(@"[diag:%@] 相关类: %@", reason, ms.length ? ms : @"(无)");
    }
    NDLog(@"[diag] NSClassFromString: UIKeyboardDockView=%@ KeyBoardCollectionView=%@ UIKeyboardDockItem=%@",
          NSClassFromString(@"UIKeyboardDockView"),
          NSClassFromString(@"KeyBoardCollectionView"),
          NSClassFromString(@"UIKeyboardDockItem"));

    // 2) 打印键盘窗口的视图树
    Class winCls = NSClassFromString(@"UIRemoteKeyboardWindow");
    UIWindow *win = nil;
    if (winCls) {
        for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
            if (![sc isKindOfClass:[UIWindowScene class]]) continue;
            for (UIWindow *w in ((UIWindowScene *)sc).windows)
                if ([w isKindOfClass:winCls]) { win = w; break; }
            if (win) break;
        }
    }
    if (!win) { NDLog(@"[diag] 没有 UIRemoteKeyboardWindow"); return; }
    NDLog(@"[diag] 键盘窗口 %@ frame=%@\n%@", NSStringFromClass([win class]),
          NSStringFromCGRect(win.frame), NDViewTree(win, 0, 7));
}

static void NDDiagnoseOnce(void) {
    static NSTimeInterval last = 0;
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (now - last < 3) return;
    last = now;
    NDDiagnoseKeyboard(@"didShow");
}

#pragma mark - 初始化

%ctor {
    @autoreleasepool {
        NDLog(@"===== NiceDock 1.0.0 已注入 pid=%d %@ =====",
              getpid(), [[NSProcessInfo processInfo] processName]);
        NDLog(@"bundle=%@ UIKit=%@",
              [[NSBundle mainBundle] bundleIdentifier],
              NSClassFromString(@"UIKeyboardDockView") ? @"有 UIKeyboardDockView" : @"无 UIKeyboardDockView");

        [[NDSettings shared] reload];

        // 设置界面改完之后的通知（Darwin 通知可以跨进程）
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                        NULL, NDPreferencesChanged,
                                        CFSTR(ND_PREF_CHANGED_NOTIFY), NULL,
                                        CFNotificationSuspensionBehaviorDeliverImmediately);

        // 兜底：-initWithFrame: 太早 / 换键盘时，等键盘弹出后再找一次 dock
        [[NSNotificationCenter defaultCenter] addObserverForName:UIKeyboardDidShowNotification
                                                          object:nil
                                                           queue:[NSOperationQueue mainQueue]
                                                      usingBlock:^(NSNotification *note) {
            [[NDDockManager shared] attachIfNeeded];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{ NDDiagnoseOnce(); });
        }];

        // 预加载历史
        (void)[[NDStore shared] history];
    }
}
