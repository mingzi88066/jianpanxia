//
//  NDSettings.m
//  NiceDock
//

#import "NDSettings.h"
#import "NDCommon.h"

NSArray *nd_default_dock_buttons(void);
NSArray *nd_normalize_buttons(NSArray *raw);
NSInteger nd_tag_for_name(NSString *name);

UIColor *NDColorFromString(NSString *s, UIColor *fallback) {
    if (![s isKindOfClass:[NSString class]] || s.length == 0) return fallback;
    // 原版支持 "颜色1/颜色2" : 颜色1 = 暗黑模式, 颜色2 = 其它模式
    NSString *use = s;
    NSArray *parts = [s componentsSeparatedByString:@"/"];
    if (parts.count == 2) {
        BOOL dark = NO;
        if (@available(iOS 13.0, *)) {
            dark = (UITraitCollection.currentTraitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
        }
        use = dark ? parts[0] : parts[1];
        if (use.length == 0) use = dark ? parts[1] : parts[0];
    }
    use = [use stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if (![use hasPrefix:@"#"]) use = [@"#" stringByAppendingString:use];
    if (use.length < 7) return fallback;

    unsigned int r = 0, g = 0, b = 0, a = 255;
    NSString *hex = [use substringFromIndex:1];
    NSScanner *sc = [NSScanner scannerWithString:hex];
    unsigned long long v = 0;
    if (![sc scanHexLongLong:&v]) return fallback;
    if (hex.length >= 8) {          // #RRGGBBAA
        r = (v >> 24) & 0xFF; g = (v >> 16) & 0xFF; b = (v >> 8) & 0xFF; a = v & 0xFF;
    } else {                        // #RRGGBB
        r = (v >> 16) & 0xFF; g = (v >> 8) & 0xFF; b = v & 0xFF;
    }
    return [UIColor colorWithRed:r/255.0 green:g/255.0 blue:b/255.0 alpha:a/255.0];
}

@implementation NDSettings {
    NSDictionary *_cache;
}

+ (instancetype)shared {
    static NDSettings *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [NDSettings new]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        [self reload];
    }
    return self;
}

- (void)reload {
    CFPreferencesAppSynchronize((__bridge CFStringRef)ND_DOMAIN);
    CFStringRef app = (__bridge CFStringRef)ND_DOMAIN;
    CFArrayRef keys = CFPreferencesCopyKeyList(app, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    if (keys) {
        CFDictionaryRef dict = CFPreferencesCopyMultiple(keys, app, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
        if (dict) {
            d = [(__bridge NSDictionary *)dict mutableCopy];
            CFRelease(dict);
        }
        CFRelease(keys);
    }
    _cache = d;
}

- (id)valueForKey:(NSString *)key def:(id)def {
    id v = _cache[key];
    if (!v || v == (id)kCFNull) return def;
    return v;
}

- (BOOL)boolForKey:(NSString *)key def:(BOOL)def {
    id v = _cache[key];
    if (!v) return def;
    return [v boolValue];
}

- (CGFloat)floatForKey:(NSString *)key def:(CGFloat)def {
    id v = _cache[key];
    if (!v) return def;
    return [v doubleValue];
}

- (NSInteger)intForKey:(NSString *)key def:(NSInteger)def {
    id v = _cache[key];
    if (!v) return def;
    return [v integerValue];
}

#pragma mark - 开关

- (BOOL)enabled          { return [self boolForKey:@"commtextenable" def:YES]; }
- (BOOL)hideEarthMic     { return [self boolForKey:@"hideearthmic" def:NO]; }
- (BOOL)hideDictationPad { return [self boolForKey:@"hidekeyboard" def:NO]; }
- (BOOL)popWhenSelect    { return [self boolForKey:@"popwhenselect" def:YES]; }
- (BOOL)vibrate          { return [self boolForKey:@"kbdvibration" def:NO]; }
- (NSInteger)vibrateMode { return [self intForKey:@"kbdvibrationmode" def:0]; }

#pragma mark - 布局

- (CGFloat)groupOffsetX  { return [self floatForKey:@"groupoffsetx" def:0.0]; }
- (CGFloat)groupOffsetY  { return [self floatForKey:@"groupoffsety" def:0.0]; }
- (NSInteger)historyCounts  { return MAX(10, [self intForKey:@"historycounts" def:150]); }
- (NSInteger)historyColumns { return MAX(1, [self intForKey:@"textgroupitemcount" def:2]); }

#pragma mark - 剪贴板

- (BOOL)watchClipboard { return [self boolForKey:@"watchpsb" def:YES]; }
- (BOOL)continuity     { return [self boolForKey:@"continuitypb" def:NO]; }
- (NSArray *)exceptApps {
    id v = [self valueForKey:@"exceptcopyapps" def:@[]];
    return [v isKindOfClass:[NSArray class]] ? v : @[];
}

#pragma mark - 按钮样式

- (CGFloat)btnWidth     { return [self floatForKey:@"tbs_width" def:44.0]; }
- (CGFloat)btnHeight    { return [self floatForKey:@"tbs_height" def:40.0]; }
- (CGFloat)btnRadius    { return [self floatForKey:@"tbs_cradius" def:5.0]; }
- (CGFloat)btnFontSize  { return [self floatForKey:@"tbs_fontsize" def:12.0]; }
- (CGFloat)btnIconSize  { return [self floatForKey:@"tbs_sbiconsize" def:18.0]; }
- (CGFloat)btnBgAlpha   { return [self floatForKey:@"tbs_bgalpha" def:1.0]; }
- (BOOL)btnBoldFont     { return [self boolForKey:@"tbs_boldfont" def:NO]; }
- (BOOL)btnKeepWidth    { return [self boolForKey:@"tbs_keepwidth" def:NO]; }

- (UIColor *)btnBgColor {
    UIColor *def = [UIColor colorWithWhite:1.0 alpha:0.85];
    id v = [self valueForKey:@"tbs_bgcolor" def:nil];
    if ([v isKindOfClass:[NSDictionary class]]) {
        NSString *s = v[@"color"] ?: v[@"value"];
        return NDColorFromString(s, def);
    }
    return NDColorFromString(v, def);
}

- (UIColor *)btnBorderColor {
    id v = [self valueForKey:@"tbs_bdcolor" def:nil];
    if ([v isKindOfClass:[NSDictionary class]]) return NDColorFromString(v[@"color"], nil);
    return NDColorFromString(v, nil);
}

- (UIColor *)btnTextColor {
    UIColor *def = [UIColor labelColor];
    id v = [self valueForKey:@"tbs_textcolor" def:nil];
    if ([v isKindOfClass:[NSDictionary class]]) return NDColorFromString(v[@"color"], def);
    return NDColorFromString(v, def);
}

#pragma mark - 数据

- (NSArray *)dockButtons {
    id v = [self valueForKey:@"commbuttons" def:nil];
    if ([v isKindOfClass:[NSArray class]] && [v count]) return nd_normalize_buttons(v);
    return nd_default_dock_buttons();
}

- (NSArray *)shortcutButtons {
    id v = [self valueForKey:@"shortcutbuttons" def:nil];
    if ([v isKindOfClass:[NSArray class]]) return v;
    return @[];
}

@end

#pragma mark - 默认按钮

NSArray *nd_default_dock_buttons(void) {
    // 与截图一致的默认布局: 上排 全选/复制/粘贴/撤销/听写, 下排 编程/历史/左移/右移/关闭
    return @[
        @{@"btntype": @1, @"title": @"全选", @"icontype": @1, @"icontext": @"text.cursor",
          @"hotkeytype": @{@"name": @"selectall", @"tag": @(1019), @"visible": @1}},
        @{@"btntype": @1, @"title": @"复制", @"icontype": @1, @"icontext": @"doc.on.doc",
          @"hotkeytype": @{@"name": @"copy", @"tag": @(1006), @"visible": @1}},
        @{@"btntype": @1, @"title": @"粘贴", @"icontype": @1, @"icontext": @"doc.on.clipboard",
          @"hotkeytype": @{@"name": @"paste", @"tag": @(1007), @"visible": @1}},
        @{@"btntype": @1, @"title": @"撤销", @"icontype": @1, @"icontext": @"arrow.uturn.backward",
          @"hotkeytype": @{@"name": @"undo", @"tag": @(1001), @"visible": @1}},
        @{@"btntype": @1, @"title": @"听写", @"icontype": @1, @"icontext": @"mic",
          @"hotkeytype": @{@"name": @"dictate", @"tag": @(1012), @"visible": @1}},
        @{@"btntype": @0, @"title": @"编程", @"icontype": @1, @"icontext": @"chevron.left.forwardslash.chevron.right",
          @"hotkeytype": @{@"name": @"flagtag", @"tag": @(1010), @"visible": @1}, @"grouptag": @2003,
          @"list": @[]},
        @{@"btntype": @0, @"title": @"历史", @"icontype": @1, @"icontext": @"circle.grid.3x3",
          @"hotkeytype": @{@"name": @"flagtag", @"tag": @(1010), @"visible": @1}, @"list": @[]},
        @{@"btntype": @1, @"title": @"左移", @"icontype": @1, @"icontext": @"arrow.left.circle",
          @"hotkeytype": @{@"name": @"curl", @"tag": @(1004), @"visible": @1}},
        @{@"btntype": @1, @"title": @"右移", @"icontype": @1, @"icontext": @"arrow.right.circle",
          @"hotkeytype": @{@"name": @"curr", @"tag": @(1005), @"visible": @1}},
        @{@"btntype": @1, @"title": @"关闭", @"icontype": @1, @"icontext": @"keyboard",
          @"hotkeytype": @{@"name": @"closekeyboard", @"tag": @(1014), @"visible": @1}},
    ];
}

NSArray *nd_normalize_buttons(NSArray *raw) {
    NSMutableArray *out = [NSMutableArray array];
    for (id b in raw) {
        if (![b isKindOfClass:[NSDictionary class]]) continue;
        NSMutableDictionary *d = [b mutableCopy];
        // 原版主题格式: 真正的按钮字典在 data 里
        if (!d[@"btntype"] && [d[@"data"] isKindOfClass:[NSDictionary class]]) {
            NSMutableDictionary *inner = [d[@"data"] mutableCopy];
            if (d[@"tag"]) inner[@"tag"] = d[@"tag"];
            d = inner;
        }
        if (d[@"hotkeytype"] && [d[@"hotkeytype"] isKindOfClass:[NSDictionary class]]) {
            NSInteger tag = [d[@"hotkeytype"][@"tag"] integerValue];
            if (tag == 0) tag = nd_tag_for_name(d[@"hotkeytype"][@"name"]);
            d[@"hotkeytype"] = [d[@"hotkeytype"] mutableCopy];
            d[@"hotkeytype"][@"tag"] = @(tag);
        }
        if (!d[@"btntype"]) d[@"btntype"] = @1;
        [out addObject:d];
    }
    return out;
}

NSInteger nd_tag_for_name(NSString *name) {
    static NSDictionary *map;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        map = @{
            @"undo": @1001, @"redo": @1002, @"backspace": @1003,
            @"curl": @1004, @"curr": @1005,
            @"copy": @1006, @"paste": @1007, @"delete": @1008, @"cut": @1009,
            @"flagtag": @1010, @"input": @1011, @"dictate": @1012,
            @"clear": @1013, @"closekeyboard": @1014, @"newline": @1015,
            @"translate": @1016, @"CUR_HEADER": @1017, @"CUR_FOOTER": @1018,
            @"selectall": @1019,
        };
    });
    if (![name isKindOfClass:[NSString class]]) return 0;
    NSNumber *n = map[name];
    return n ? n.integerValue : 0;
}

NSString *nd_name_for_tag(NSInteger tag) {
    static NSDictionary *rev;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        rev = @{
            @1001: @"undo", @1002: @"redo", @1003: @"backspace",
            @1004: @"curl", @1005: @"curr",
            @1006: @"copy", @1007: @"paste", @1008: @"delete", @1009: @"cut",
            @1010: @"flagtag", @1011: @"input", @1012: @"dictate",
            @1013: @"clear", @1014: @"closekeyboard", @1015: @"newline",
            @1016: @"translate", @1017: @"CUR_HEADER", @1018: @"CUR_FOOTER",
            @1019: @"selectall",
        };
    });
    return rev[@(tag)] ?: @"copy";
}
