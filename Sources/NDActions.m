//
//  NDActions.m
//  NiceDock
//
//  动作实现：与原版 shortcutAction:Sender:Mtype: 的 19 个分支一一对应
//

#import "NDActions.h"
#import "NDStore.h"
#import "NDCommon.h"
#import <AudioToolbox/AudioToolbox.h>
#import <objc/runtime.h>

#pragma mark - 私有 API

@interface UIKeyboardImpl : NSObject
+ (instancetype)activeInstance;
+ (instancetype)sharedInstance;
- (void)hideKeyboard;
- (void)handleClear;
- (void)deleteFromInput;
- (void)deleteBackward;
- (void)insertText:(NSString *)text;
- (void)handleInputModeListFromView:(UIView *)v withEvent:(nullable UIEvent *)e;
- (void)advanceToNextInputMode;
- (void)startDictation;
- (void)stopDictation;
- (BOOL)isDictationRunning;
@end

#pragma mark - 工具

@implementation NSDictionary (ND)
- (id)nd_objectForKey:(id)k def:(id)def {
    id v = self[k];
    return v ?: def;
}
@end

UINotificationFeedbackGenerator *nd_haptic(void) {
    static UINotificationFeedbackGenerator *g;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ g = [UINotificationFeedbackGenerator new]; });
    return g;
}

void nd_vibrate_if_needed(void) {
    if (![NDSettings shared].vibrate) return;
    // 1520 = 系统键盘按键音(带轻微振动)
    AudioServicesPlaySystemSound(1520);
}

static UIWindow *NDKeyWindow(void) {
    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            if (scene.activationState != UISceneActivationStateForegroundActive) continue;
            for (UIWindow *w in ((UIWindowScene *)scene).windows) {
                if (w.isKeyWindow) return w;
            }
        }
    }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    return [UIApplication sharedApplication].keyWindow;   // 仅作 iOS 12 及以下的兜底
#pragma clang diagnostic pop
}

@implementation NDActions

+ (id<UITextInput>)currentTextInput {
    Class implCls = NSClassFromString(@"UIKeyboardImpl");
    if (implCls) {
        id impl = [implCls performSelector:@selector(activeInstance)];
        if (impl && [impl respondsToSelector:@selector(selectedTextRange)] &&
            [impl respondsToSelector:@selector(insertText:)]) {
            return (id<UITextInput>)impl;
        }
    }
    // 兜底：全局找第一响应者
    UIWindow *w = NDKeyWindow();
    UIResponder *r = [self firstResponderIn:w];
    if ([r conformsToProtocol:@protocol(UITextInput)]) return (id<UITextInput>)r;
    return nil;
}

+ (UIResponder *)firstResponderIn:(UIResponder *)r {
    if (!r) return nil;
    if ([r isFirstResponder]) return r;
    if ([r isKindOfClass:[UIView class]]) {
        for (UIView *sub in ((UIView *)r).subviews) {
            UIResponder *f = [self firstResponderIn:sub];
            if (f) return f;
        }
    } else if ([r isKindOfClass:[UIViewController class]]) {
        UIViewController *vc = (UIViewController *)r;
        UIResponder *f = [self firstResponderIn:vc.view];
        if (f) return f;
        for (UIViewController *child in vc.childViewControllers) {
            f = [self firstResponderIn:child];
            if (f) return f;
        }
    }
    return nil;
}

+ (void)insertText:(NSString *)text {
    if (!text.length) return;
    id input = [self currentTextInput];
    if (input && [input respondsToSelector:@selector(insertText:)]) {
        [(id)input insertText:text];
        return;
    }
    Class implCls = NSClassFromString(@"UIKeyboardImpl");
    id impl = [implCls performSelector:@selector(activeInstance)];
    if (impl && [impl respondsToSelector:@selector(insertText:)])
        [impl insertText:text];
}

#pragma mark - 选区工具

static NSInteger NDSelectionLength(id<UITextInput> input) {
    UITextRange *r = input.selectedTextRange;
    if (!r) return 0;
    return [input offsetFromPosition:r.start toPosition:r.end];
}

static void NDSetCaret(id<UITextInput> input, UITextPosition *p) {
    if (!p) return;
    UITextRange *r = [input textRangeFromPosition:p toPosition:p];
    if (r) input.selectedTextRange = r;
}

static void NDSelectAll(id<UITextInput> input) {
    if (!input) return;
    if ([input respondsToSelector:@selector(selectAll:)]) {
        [(id)input selectAll:nil];
        return;
    }
    UITextPosition *b = input.beginningOfDocument;
    UITextPosition *e = input.endOfDocument;
    UITextRange *r = [input textRangeFromPosition:b toPosition:e];
    if (r) input.selectedTextRange = r;
}

#pragma mark - 主入口

+ (void)perform:(NSDictionary *)button hostView:(UIView *)host {
    if (![button isKindOfClass:[NSDictionary class]]) return;

    NSInteger btntype = [button[@"btntype"] integerValue];
    if (btntype == NDButtonTypeApp) {
        NSString *bid = button[@"bundleid"] ?: button[@"hotkeytype"][@"name"];
        if (bid.length) [self openApp:bid];
        return;
    }
    if (btntype == NDButtonTypeGroup) return;   // 由 DockBar 处理（弹分组面板）

    NSDictionary *hk = button[@"hotkeytype"];
    NSString *name = hk[@"name"];
    NSInteger tag = [hk[@"tag"] integerValue];
    if (tag == 0) tag = nd_tag_for_name(name);

    nd_vibrate_if_needed();
    [self performAction:(NDActionType)tag hostView:host];
}

+ (BOOL)performAction:(NDActionType)type hostView:(UIView *)host {
    id<UITextInput> input = [self currentTextInput];
    Class implCls = NSClassFromString(@"UIKeyboardImpl");
    id impl = [implCls performSelector:@selector(activeInstance)];

    switch (type) {
        case NDActionUndo: {
            if (![input respondsToSelector:@selector(undoManager)]) return NO;
            [[(id)input undoManager] undo];
            return YES;
        }
        case NDActionRedo: {
            if (![input respondsToSelector:@selector(undoManager)]) return NO;
            [[(id)input undoManager] redo];
            return YES;
        }
        case NDActionBackspace: {
            if (impl && [impl respondsToSelector:@selector(deleteFromInput)])
                [impl deleteFromInput];
            else if (impl && [impl respondsToSelector:@selector(deleteBackward)])
                [impl deleteBackward];
            return YES;
        }
        case NDActionCursorLeft:
        case NDActionCursorRight: {
            if (!input) return NO;
            UITextRange *sel = input.selectedTextRange;
            if (!sel) return NO;
            NSInteger len = NDSelectionLength(input);
            if (len != 0) {
                // 有选区时：左移收缩到起点，右移收缩到终点
                NDSetCaret(input, (type == NDActionCursorLeft) ? sel.start : sel.end);
                return YES;
            }
            NSInteger off = (type == NDActionCursorLeft) ? -1 : 1;
            UITextPosition *p = [input positionFromPosition:sel.start offset:off];
            if (p) NDSetCaret(input, p);
            return YES;
        }
        case NDActionCopy: {
            if (!input) return NO;
            if (NDSelectionLength(input) == 0) NDSelectAll(input);
            if ([input respondsToSelector:@selector(copy:)]) [(id)input copy:nil];
            return YES;
        }
        case NDActionCut: {
            if (!input) return NO;
            if (NDSelectionLength(input) == 0) NDSelectAll(input);
            if ([input respondsToSelector:@selector(cut:)]) [(id)input cut:nil];
            return YES;
        }
        case NDActionPaste: {
            if (!input) return NO;
            if ([input respondsToSelector:@selector(paste:)]) [(id)input paste:nil];
            return YES;
        }
        case NDActionDelete: {
            if (!input) return NO;
            if (NDSelectionLength(input) == 0) {
                UITextRange *sel = input.selectedTextRange;
                UITextPosition *p = [input positionFromPosition:sel.end offset:1];
                if (p) {
                    UITextRange *r = [input textRangeFromPosition:sel.start toPosition:p];
                    if (r) input.selectedTextRange = r;
                }
            }
            if (impl && [impl respondsToSelector:@selector(deleteBackward)])
                [impl deleteBackward];
            return YES;
        }
        case NDActionClear: {
            if (impl && [impl respondsToSelector:@selector(handleClear)]) {
                [impl handleClear];
                return YES;
            }
            NDSelectAll(input);
            if (impl && [impl respondsToSelector:@selector(deleteBackward)]) [impl deleteBackward];
            return YES;
        }
        case NDActionCloseKeyboard: {
            if (impl && [impl respondsToSelector:@selector(hideKeyboard)]) {
                [impl hideKeyboard];
                return YES;
            }
            [[UIApplication sharedApplication] sendAction:@selector(resignFirstResponder)
                                                   to:nil from:nil forEvent:nil];
            return YES;
        }
        case NDActionNewline: {
            [self insertText:@"\n"];
            return YES;
        }
        case NDActionTextStart: {
            if (!input) return NO;
            NDSetCaret(input, input.beginningOfDocument);
            return YES;
        }
        case NDActionTextEnd: {
            if (!input) return NO;
            NDSetCaret(input, input.endOfDocument);
            return YES;
        }
        case NDActionSelectAll: {
            NDSelectAll(input);
            return YES;
        }
        case NDActionInputMode: {
            if (impl && [impl respondsToSelector:@selector(handleInputModeListFromView:withEvent:)]) {
                UIEvent *noEvent = nil;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wnonnull"
                [impl handleInputModeListFromView:host withEvent:noEvent];
#pragma clang diagnostic pop
                return YES;
            }
            if (impl && [impl respondsToSelector:@selector(advanceToNextInputMode)])
                [impl advanceToNextInputMode];
            return YES;
        }
        case NDActionDictate: {
            if (!impl) return NO;
            if ([impl respondsToSelector:@selector(isDictationRunning)] &&
                [impl respondsToSelector:@selector(stopDictation)] &&
                [impl isDictationRunning]) {
                [impl stopDictation];
            } else if ([impl respondsToSelector:@selector(startDictation)]) {
                [impl startDictation];
            }
            return YES;
        }
        case NDActionTranslate: {
            [self translateCurrentSelection];
            return YES;
        }
        default:
            return NO;
    }
}

#pragma mark - 打开应用

+ (void)openApp:(NSString *)bundleId {
    Class lsCls = NSClassFromString(@"LSApplicationWorkspace");
    id ws = [lsCls performSelector:@selector(defaultWorkspace)];
    if ([ws respondsToSelector:@selector(openApplicationWithBundleID:)])
        [ws performSelector:@selector(openApplicationWithBundleID:) withObject:bundleId];
}

#pragma mark - 翻译（与原版"翻译按键"等价：取选中文本/整篇 → 在线翻译 → 替换或粘贴）

+ (void)translateCurrentSelection {
    id<UITextInput> input = [self currentTextInput];
    if (!input) return;
    NSString *text = nil;
    UITextRange *r = input.selectedTextRange;
    if (r && NDSelectionLength(input) > 0) {
        text = [input textInRange:r];
    } else {
        UITextRange *all = [input textRangeFromPosition:input.beginningOfDocument
                                            toPosition:input.endOfDocument];
        text = all ? [input textInRange:all] : nil;
    }
    if (!text.length) return;

    NSString *target = [[NDSettings shared] valueForKey:@"reverselanguage" def:@"en"];
    NSString *src = [[NDSettings shared] valueForKey:@"nativelanguage" def:@"zh-CN"];
    NSString *sl = @"auto";
    if ([[NDSettings shared] intForKey:@"transmode" def:0] == 0) sl = src ?: @"auto";
    if ([target isEqualToString:sl]) target = @"en";

    NSString *q = [text stringByAddingPercentEncodingWithAllowedCharacters:
                   [NSCharacterSet URLQueryAllowedCharacterSet]];
    NSString *url = [NSString stringWithFormat:
        @"https://translate.googleapis.com/translate_a/single?client=gtx&sl=%@&tl=%@&dt=t&q=%@",
        sl, target, q];

    NSURLSessionDataTask *task =
    [[NSURLSession sharedSession] dataTaskWithURL:[NSURL URLWithString:url]
                                 completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        NSString *out = nil;
        if (data) {
            id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
            if ([json isKindOfClass:[NSArray class]] && [json count] && [json[0] isKindOfClass:[NSArray class]]) {
                NSMutableString *ms = [NSMutableString string];
                for (id seg in json[0]) {
                    if ([seg isKindOfClass:[NSArray class]] && [seg count] && [seg[0] isKindOfClass:[NSString class]])
                        [ms appendString:seg[0]];
                }
                if (ms.length) out = ms;
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (out.length) {
                id inp = [self currentTextInput];
                if (inp && [inp respondsToSelector:@selector(insertText:)])
                    [(id)inp insertText:out];
            } else {
                UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"翻译失败"
                                                                           message:@"网络不可用或语言不支持"
                                                                    preferredStyle:UIAlertControllerStyleAlert];
                [ac addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleCancel handler:nil]];
                [[self topViewController] presentViewController:ac animated:YES completion:nil];
            }
        });
    }];
    [task resume];
}

+ (UIViewController *)topViewController {
    UIWindow *w = NDKeyWindow();
    UIViewController *vc = w.rootViewController;
    while (vc.presentedViewController) vc = vc.presentedViewController;
    return vc;
}

@end
