//
//  NDStore.m
//  NiceDock
//

#import "NDStore.h"
#import "NDSettings.h"
#import "NDCommon.h"

NSString *NDHistoryDidChangeNotification = @"NDHistoryDidChangeNotification";

static NSString *const kGroupsKey  = @"commgroups";     // 分组数组
static NSString *const kHistoryFile = @"NiceLogX_history.plist";

@implementation NDPhrase
+ (instancetype)fromDict:(NSDictionary *)d {
    NDPhrase *p = [NDPhrase new];
    p.title = d[@"title"] ?: d[@"name"] ?: @"";
    p.text  = d[@"text"] ?: d[@"value"] ?: @"";
    p.tag   = [d[@"tag"] integerValue];
    return p;
}
- (NSDictionary *)toDict {
    return @{@"title": self.title ?: @"",
             @"text": self.text ?: @"",
             @"tag": @(self.tag)};
}
@end

@implementation NDGroup
+ (instancetype)fromDict:(NSDictionary *)d {
    NDGroup *g = [NDGroup new];
    g.name = d[@"name"] ?: @"";
    g.tag = [d[@"tag"] integerValue];
    g.visible = d[@"visible"] ? [d[@"visible"] boolValue] : YES;
    g.items = [NSMutableArray array];
    id list = d[@"list"];
    if ([list isKindOfClass:[NSArray class]]) {
        for (id it in list) {
            if ([it isKindOfClass:[NSDictionary class]])
                [g.items addObject:[NDPhrase fromDict:it]];
        }
    }
    return g;
}
- (NSDictionary *)toDict {
    NSMutableArray *arr = [NSMutableArray array];
    for (NDPhrase *p in self.items) [arr addObject:[p toDict]];
    return @{@"name": self.name ?: @"",
             @"tag": @(self.tag),
             @"visible": @(self.visible),
             @"list": arr};
}
@end

@implementation NDHistoryItem
@end

@implementation NDStore {
    NSArray<NDGroup *> *_groups;
    NSMutableArray<NDHistoryItem *> *_history;
    NSString *_historyPath;
    dispatch_queue_t _q;
}

+ (instancetype)shared {
    static NDStore *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [NDStore new]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        _q = dispatch_queue_create("com.nicedock.store", DISPATCH_QUEUE_SERIAL);
        _historyPath = [self resolveHistoryPath];
        [self loadHistory];
    }
    return self;
}

#pragma mark - 路径

- (NSArray<NSString *> *)candidatePaths {
    NSMutableArray *a = [NSMutableArray array];
    // 1) 与原版一致的共享位置（SpringBoard / 守护进程可写）
    [a addObject:@"/var/mobile/Library/Preferences/NiceiOS/NiceLogX_history.plist"];
    [a addObject:@"/var/mobile/Library/Caches/NiceLogX_history.plist"];
    // 2) 沙盒内兜底
    NSString *tmp = NSTemporaryDirectory();
    if (tmp) [a addObject:[tmp stringByAppendingPathComponent:kHistoryFile]];
    return a;
}

- (NSString *)resolveHistoryPath {
    for (NSString *p in [self candidatePaths]) {
        NSString *dir = [p stringByDeletingLastPathComponent];
        [[NSFileManager defaultManager] createDirectoryAtPath:dir
                                  withIntermediateDirectories:YES
                                                   attributes:nil
                                                        error:NULL];
        // 可读即可用
        if ([[NSFileManager defaultManager] isReadableFileAtPath:p]) return p;
    }
    for (NSString *p in [self candidatePaths]) {
        NSString *dir = [p stringByDeletingLastPathComponent];
        if ([[NSFileManager defaultManager] isWritableFileAtPath:dir] ||
            [[NSFileManager defaultManager] createFileAtPath:p contents:nil attributes:nil]) {
            return p;
        }
    }
    NSString *tmp = NSTemporaryDirectory();
    return tmp ? [tmp stringByAppendingPathComponent:kHistoryFile] : nil;
}

#pragma mark - 分组

- (NSArray<NDGroup *> *)groups {
    if (_groups) return _groups;
    NSMutableArray *out = [NSMutableArray array];
    id raw = [(NSDictionary *)[self prefDict] objectForKey:kGroupsKey];
    if ([raw isKindOfClass:[NSArray class]]) {
        for (id d in raw) {
            if ([d isKindOfClass:[NSDictionary class]])
                [out addObject:[NDGroup fromDict:d]];
        }
    }
    if (!out.count) {
        NDGroup *g = [NDGroup new];
        g.name = @"历史";
        g.tag = 1010;
        g.visible = YES;
        g.items = [NSMutableArray array];
        [out addObject:g];

        NDGroup *w = [NDGroup new];
        w.name = @"工作";
        w.tag = 2001;
        w.visible = YES;
        w.items = [NSMutableArray array];
        [out addObject:w];

        NDGroup *s = [NDGroup new];
        s.name = @"学习";
        s.tag = 2002;
        s.visible = YES;
        s.items = [NSMutableArray array];
        [out addObject:s];

        // 「编程」常用语：截图里那颗 </> 按钮，点开是一排代码符号
        NDGroup *c = [NDGroup new];
        c.name = @"编程";
        c.tag = 2003;
        c.visible = YES;
        c.items = [NSMutableArray array];
        NSArray *symbols = @[@"{}", @"()", @"[]", @"<>", @";", @":", @",", @".",
                             @"=", @"==", @"=>", @"->", @"&&", @"||", @"!",
                             @"\"\"", @"''", @"//", @"#", @"$", @"@", @"\\"];
        NSInteger st = 1;
        for (NSString *sym in symbols) {
            NDPhrase *p = [NDPhrase new];
            p.title = sym;
            p.text = sym;
            p.tag = st++;
            [c.items addObject:p];
        }
        [out addObject:c];
    }
    _groups = out;
    return _groups;
}

- (NSDictionary *)prefDict {
    CFStringRef app = (__bridge CFStringRef)ND_DOMAIN;
    CFArrayRef keys = CFPreferencesCopyKeyList(app, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    if (!keys) return @{};
    CFDictionaryRef d = CFPreferencesCopyMultiple(keys, app, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    NSDictionary *r = d ? (__bridge_transfer NSDictionary *)d : @{};
    CFRelease(keys);
    return r;
}

- (NDGroup *)groupWithTag:(NSInteger)tag {
    for (NDGroup *g in [self groups]) if (g.tag == tag) return g;
    return nil;
}

- (NDGroup *)groupWithName:(NSString *)name {
    for (NDGroup *g in [self groups]) if ([g.name isEqualToString:name]) return g;
    return nil;
}

- (void)saveGroups:(NSArray<NDGroup *> *)groups {
    _groups = [groups copy];
    NSMutableArray *arr = [NSMutableArray array];
    for (NDGroup *g in groups) [arr addObject:[g toDict]];
    CFPreferencesSetAppValue((__bridge CFStringRef)kGroupsKey, (__bridge CFPropertyListRef)arr,
                             (__bridge CFStringRef)ND_DOMAIN);
    CFPreferencesAppSynchronize((__bridge CFStringRef)ND_DOMAIN);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         CFSTR(ND_PREF_CHANGED_NOTIFY), NULL, NULL, true);
}

- (void)reloadGroups {
    _groups = nil;
    [self loadHistory];
}

#pragma mark - 历史

- (void)loadHistory {
    _history = [NSMutableArray array];
    NSString *p = _historyPath;
    if (!p) return;
    NSArray *raw = [NSArray arrayWithContentsOfFile:p];
    if (![raw isKindOfClass:[NSArray class]]) return;
    for (id d in raw) {
        if (![d isKindOfClass:[NSDictionary class]]) continue;
        NDHistoryItem *it = [NDHistoryItem new];
        it.text = d[@"text"] ?: @"";
        it.app  = d[@"app"] ?: @"";
        it.date = [d[@"date"] doubleValue];
        if (it.text.length) [_history addObject:it];
    }
}

- (void)persistHistory {
    NSString *p = _historyPath;
    if (!p) return;
    NSMutableArray *arr = [NSMutableArray array];
    for (NDHistoryItem *it in _history) {
        [arr addObject:@{@"text": it.text ?: @"",
                         @"app": it.app ?: @"",
                         @"date": @(it.date)}];
    }
    [arr writeToFile:p atomically:YES];
}

- (NSArray<NDHistoryItem *> *)history {
    __block NSArray *r;
    dispatch_sync(_q, ^{ r = [_history copy]; });
    return r;
}

- (void)addHistoryText:(NSString *)text app:(NSString *)app {
    if (![text isKindOfClass:[NSString class]] || text.length == 0) return;
    NSString *trim = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!trim.length) return;

    dispatch_async(_q, ^{
        if (self->_history.count && [self->_history.firstObject.text isEqualToString:text]) return;
        for (NSInteger i = 0; i < (NSInteger)self->_history.count; i++) {
            if ([self->_history[i].text isEqualToString:text]) {
                [self->_history removeObjectAtIndex:i];
                break;
            }
        }
        NDHistoryItem *it = [NDHistoryItem new];
        it.text = text;
        it.app = app ?: @"";
        it.date = [[NSDate date] timeIntervalSince1970];
        [self->_history insertObject:it atIndex:0];

        NSInteger max = [NDSettings shared].historyCounts;
        while ((NSInteger)self->_history.count > max) [self->_history removeLastObject];
        [self persistHistory];
        dispatch_async(dispatch_get_main_queue(), ^{
            [[NSNotificationCenter defaultCenter] postNotificationName:NDHistoryDidChangeNotification object:nil];
        });
    });
}

- (void)removeHistoryAt:(NSInteger)idx {
    dispatch_async(_q, ^{
        if (idx < 0 || idx >= (NSInteger)self->_history.count) return;
        [self->_history removeObjectAtIndex:idx];
        [self persistHistory];
    });
}

- (void)clearHistory {
    dispatch_async(_q, ^{
        [self->_history removeAllObjects];
        [self persistHistory];
        dispatch_async(dispatch_get_main_queue(), ^{
            [[NSNotificationCenter defaultCenter] postNotificationName:NDHistoryDidChangeNotification object:nil];
        });
    });
}

@end
