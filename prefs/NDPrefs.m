//
//  NDPrefs.m
//  NiceDockPrefs
//
//  设置界面：与原版「键盘 Dock 栏快捷键」各分组一一对应
//

#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>
#import <Preferences/PSTableCell.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

#import "NDCommon.h"
#import "NDStore.h"

#define ND_LOC(key) [[NSBundle bundleForClass:[self class]] localizedStringForKey:(key) value:(key) table:@"Localizable"]

#pragma mark - 前向声明

@interface NDPrefsRootListController : PSListController
@end

@interface NDDockButtonsController : PSListController
@end

@interface NDButtonEditorController : PSListController
@property (nonatomic, assign) NSInteger index;
@end

@interface NDGroupsController : PSListController
@end

@interface NDPhrasesController : PSListController
@property (nonatomic, assign) NSInteger gindex;
@end

@interface NDShortcutsController : PSListController
@end

@interface NDChoiceController : PSListController
@property (nonatomic, strong) NSDictionary *conf;
@end

// 设置按钮点击动作：不同版本的 Preferences 头里 action ivar 名字不一致
// (action / _action)，这里统一走 runtime，避免编译期依赖。
static void NDSetSpecifierAction(PSSpecifier *sp, SEL action) {
    if (!sp || !action) return;
    Ivar iv = class_getInstanceVariable([PSSpecifier class], "action");
    if (!iv) iv = class_getInstanceVariable([PSSpecifier class], "_action");
    if (!iv) return;
    void *base = (__bridge void *)sp;
    *(SEL *)((char *)base + ivar_getOffset(iv)) = action;
}



#pragma mark - 读写

static NSMutableDictionary *NDPrefsAll(void) {
    CFStringRef app = (__bridge CFStringRef)ND_DOMAIN;
    CFPreferencesAppSynchronize(app);
    CFArrayRef keys = CFPreferencesCopyKeyList(app, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    if (keys) {
        CFDictionaryRef dict = CFPreferencesCopyMultiple(keys, app, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
        if (dict) {
            [d addEntriesFromDictionary:(__bridge NSDictionary *)dict];
            CFRelease(dict);
        }
        CFRelease(keys);
    }
    return d;
}

static void NDPrefsSet(NSString *key, id value) {
    CFPreferencesSetAppValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)value,
                             (__bridge CFStringRef)ND_DOMAIN);
    CFPreferencesAppSynchronize((__bridge CFStringRef)ND_DOMAIN);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         CFSTR(ND_PREF_CHANGED_NOTIFY), NULL, NULL, true);
}

static id NDPref(NSString *key, id def) {
    id v = NDPrefsAll()[key];
    return v ?: def;
}

#pragma mark - 测试文本框 Cell

@interface NDTestCell : PSTableCell <UITextFieldDelegate>
@property (nonatomic, strong) UITextField *field;
@end

@implementation NDTestCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier specifier:(PSSpecifier *)specifier {
    if ((self = [super initWithStyle:style reuseIdentifier:reuseIdentifier specifier:specifier])) {
        self.field = [[UITextField alloc] initWithFrame:CGRectInset(self.contentView.bounds, 15, 6)];
        self.field.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        self.field.placeholder = specifier.properties[@"placeholder"] ?: @"测试文本框";
        self.field.font = [UIFont systemFontOfSize:16];
        self.field.delegate = self;
        [self.contentView addSubview:self.field];
    }
    return self;
}
- (void)layoutSubviews { [super layoutSubviews]; }
@end

#pragma mark - 根页面

@implementation NDPrefsRootListController

- (id)specifiers {
    if (!_specifiers) {
        NSMutableArray *s = [NSMutableArray array];

        // ---- 总开关 ----
        PSSpecifier *g0 = [PSSpecifier emptyGroupSpecifier];
        [g0 setProperty:@"该功能仅支持 iPhoneX 系列设备的键盘，并且不能使用键盘位置下移的相关插件。"
                 forKey:@"footerText"];
        [s addObject:g0];
        [s addObject:[self switchCell:@"开启常用语功能" key:@"commtextenable" def:@YES]];

        // ---- 测试文本框 ----
        PSSpecifier *g1 = [PSSpecifier emptyGroupSpecifier];
        [g1 setProperty:@"这是一个测试文本框，点击文本框弹出键盘，可以直接看到你修改的效果。"
                 forKey:@"footerText"];
        [s addObject:g1];
        PSSpecifier *test = [PSSpecifier preferenceSpecifierNamed:@""
                                                           target:self
                                                              set:nil
                                                              get:nil
                                                           detail:nil
                                                             cell:PSStaticTextCell
                                                             edit:nil];
        [test setProperty:NSClassFromString(@"NDTestCell") forKey:@"cellClass"];
        [test setProperty:@"测试文本框" forKey:@"placeholder"];
        [s addObject:test];

        // ---- 布局 ----
        PSSpecifier *g2 = [PSSpecifier emptyGroupSpecifier];
        [s addObject:g2];
        NSArray *btnList = NDPref(@"commbuttons", nil);
        if (![btnList isKindOfClass:[NSArray class]] || !btnList.count) btnList = nd_default_dock_buttons();
        [s addObject:[self linkCell:@"键盘 Dock 栏快捷键"
                           detail:[NDDockButtonsController class]
                            value:[NSString stringWithFormat:@"%lu 个按钮", (unsigned long)btnList.count]]];
        [s addObject:[self switchCell:@"选择文本后退出选择界面" key:@"popwhenselect" def:@YES]];
        [s addObject:[self sliderCell:@"分组列表上下位移" key:@"groupoffsety" min:-60 max:60 def:@0]];
        [s addObject:[self sliderCell:@"分组列表左右位移" key:@"groupoffsetx" min:-60 max:60 def:@0]];

        PSSpecifier *g3 = [PSSpecifier emptyGroupSpecifier];
        [g3 setProperty:@"历史记录显示的列数" forKey:@"footerText"];
        [s addObject:g3];
        [s addObject:[self textCell:@"历史记录条数" key:@"historycounts" def:@"150" keyboard:UIKeyboardTypeNumberPad]];
        [s addObject:[self textCell:@"显示列数" key:@"textgroupitemcount" def:@"2" keyboard:UIKeyboardTypeNumberPad]];

        // ---- 隐藏系统图标 ----
        PSSpecifier *g4 = [PSSpecifier emptyGroupSpecifier];
        [g4 setProperty:@"NiceDock 自定义地球图标支持长按选择输入法" forKey:@"footerText"];
        [s addObject:g4];
        [s addObject:[self switchCell:@"隐藏地球和听写图标" key:@"hideearthmic" def:@NO]];
        [s addObject:[self switchCell:@"隐藏听写键盘图标" key:@"hidekeyboard" def:@NO]];

        // ---- 快捷键 ----
        PSSpecifier *g5 = [PSSpecifier emptyGroupSpecifier];
        [g5 setProperty:@"复制、粘贴等常用快捷键设置。" forKey:@"footerText"];
        [s addObject:g5];
        NSArray *scList = NDPref(@"shortcutbuttons", @[]);
        if (![scList isKindOfClass:[NSArray class]]) scList = @[];
        [s addObject:[self linkCell:@"菜单栏快捷键" detail:NSClassFromString(@"NDShortcutsController")
                            value:[NSString stringWithFormat:@"%lu 条", (unsigned long)scList.count]]];

        // ---- 剪贴板 ----
        PSSpecifier *g6 = [PSSpecifier emptyGroupSpecifier];
        [g6 setProperty:@"剪贴板内容发生变化时将自动增加一条记录" forKey:@"footerText"];
        [s addObject:g6];
        [s addObject:[self switchCell:@"监听剪贴板" key:@"watchpsb" def:@YES]];
        [s addObject:[self switchCell:@"剪贴板接力" key:@"continuitypb" def:@NO]];
        [s addObject:[self switchCell:@"键盘振动" key:@"kbdvibration" def:@NO]];

        // ---- 分组管理 ----
        PSSpecifier *g7 = [PSSpecifier emptyGroupSpecifier];
        [g7 setProperty:@"常用语分组 / 添加 / 修改等功能。" forKey:@"footerText"];
        [s addObject:g7];
        [s addObject:[self linkCell:@"常用语分组" detail:NSClassFromString(@"NDGroupsController")
                            value:[NSString stringWithFormat:@"%lu 组",
                                   (unsigned long)[[NDStore shared] groups].count]]];

        // ---- 复位 ----
        PSSpecifier *g8 = [PSSpecifier emptyGroupSpecifier];
        [s addObject:g8];
        PSSpecifier *reset = [PSSpecifier preferenceSpecifierNamed:@"恢复本页默认设置"
                                                            target:self
                                                               set:nil
                                                               get:nil
                                                            detail:nil
                                                              cell:PSButtonCell
                                                              edit:nil];
        NDSetSpecifierAction(reset, @selector(resetDefaults));
        [s addObject:reset];

        _specifiers = s;
    }
    return _specifiers;
}

- (PSSpecifier *)switchCell:(NSString *)name key:(NSString *)key def:(id)def {
    PSSpecifier *sp = [PSSpecifier preferenceSpecifierNamed:name
                                                     target:self
                                                        set:@selector(setPref:specifier:)
                                                        get:@selector(getPref:)
                                                     detail:nil
                                                       cell:PSSwitchCell
                                                       edit:nil];
    [sp setProperty:key forKey:@"key"];
    [sp setProperty:def forKey:@"default"];
    [sp setProperty:key forKey:@"ndkey"];
    return sp;
}

- (PSSpecifier *)sliderCell:(NSString *)name key:(NSString *)key min:(CGFloat)mn max:(CGFloat)mx def:(id)def {
    PSSpecifier *sp = [PSSpecifier preferenceSpecifierNamed:name
                                                     target:self
                                                        set:@selector(setPref:specifier:)
                                                        get:@selector(getPref:)
                                                     detail:nil
                                                       cell:PSSliderCell
                                                       edit:nil];
    [sp setProperty:key forKey:@"key"];
    [sp setProperty:@(mn) forKey:@"min"];
    [sp setProperty:@(mx) forKey:@"max"];
    [sp setProperty:def forKey:@"default"];
    [sp setProperty:@YES forKey:@"isContinuous"];
    [sp setProperty:key forKey:@"ndkey"];
    return sp;
}

- (PSSpecifier *)textCell:(NSString *)name key:(NSString *)key def:(NSString *)def keyboard:(UIKeyboardType)kb {
    PSSpecifier *sp = [PSSpecifier preferenceSpecifierNamed:name
                                                     target:self
                                                        set:@selector(setPref:specifier:)
                                                        get:@selector(getPref:)
                                                     detail:nil
                                                       cell:PSEditTextCell
                                                       edit:nil];
    [sp setProperty:key forKey:@"key"];
    [sp setProperty:def forKey:@"default"];
    [sp setProperty:@(kb) forKey:@"keyboardType"];
    [sp setProperty:key forKey:@"ndkey"];
    return sp;
}

- (PSSpecifier *)linkCell:(NSString *)name detail:(Class)cls value:(NSString *)value {
    PSSpecifier *sp = [PSSpecifier preferenceSpecifierNamed:name
                                                     target:self
                                                        set:nil
                                                        get:nil
                                                     detail:nil
                                                       cell:PSLinkCell
                                                       edit:nil];
    if (cls) {
        [sp setProperty:NSStringFromClass(cls) forKey:@"detail"];
        [sp setProperty:@YES forKey:@"isController"];
    }
    [sp setProperty:value forKey:@"value"];
    return sp;
}

- (id)getPref:(PSSpecifier *)sp {
    NSString *key = [sp propertyForKey:@"ndkey"];
    id def = [sp propertyForKey:@"default"];
    id v = NDPrefsAll()[key];
    return v ?: def;
}

- (void)setPref:(id)value specifier:(PSSpecifier *)sp {
    NSString *key = [sp propertyForKey:@"ndkey"];
    NDPrefsSet(key, value);
}

- (void)resetDefaults {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"确认操作?"
                                                                message:@"确定要复位所有设置吗?"
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [ac addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
        CFStringRef app = (__bridge CFStringRef)ND_DOMAIN;
        CFArrayRef keys = CFPreferencesCopyKeyList(app, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
        if (keys) {
            for (id k in (__bridge NSArray *)keys) {
                if ([k hasPrefix:@"commgroups"]) continue;
                CFPreferencesSetAppValue((__bridge CFStringRef)k, NULL, app);
            }
            CFRelease(keys);
        }
        CFPreferencesAppSynchronize(app);
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFSTR(ND_PREF_CHANGED_NOTIFY), NULL, NULL, true);
        [self reloadSpecifiers];
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

@end

#pragma mark - Dock 按钮列表

@implementation NDDockButtonsController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(addButton)];
    self.title = @"键盘 Dock 栏快捷键";
}

- (id)specifiers {
    NSMutableArray *s = [NSMutableArray array];
    NSArray *list = nd_normalize_buttons(NDPref(@"commbuttons", nd_default_dock_buttons()));
    for (NSInteger i = 0; i < (NSInteger)list.count; i++) {
        NSDictionary *d = list[i];
        NSString *title = d[@"title"] ?: d[@"hotkeytype"][@"name"] ?: @"按钮";
        PSSpecifier *sp = [PSSpecifier preferenceSpecifierNamed:title
                                                         target:self
                                                            set:nil
                                                            get:nil
                                                         detail:nil
                                                           cell:PSLinkCell
                                                           edit:nil];
        [sp setProperty:@"NDButtonEditorController" forKey:@"detail"];
        [sp setProperty:@YES forKey:@"isController"];
        [sp setProperty:@(i) forKey:@"index"];
        [s addObject:sp];
    }
    PSSpecifier *g = [PSSpecifier emptyGroupSpecifier];
    [g setProperty:@"长按可拖动排序（编辑模式下）。" forKey:@"footerText"];
    [s addObject:g];
    _specifiers = s;
    return _specifiers;
}

- (void)addButton {
    NSMutableArray *list = [nd_normalize_buttons(NDPref(@"commbuttons", nd_default_dock_buttons())) mutableCopy];
    [list addObject:@{@"btntype": @1, @"title": @"新按钮", @"icontype": @1,
                      @"icontext": @"star", @"hotkeytype": @{@"name": @"copy", @"tag": @1006, @"visible": @1}}];
    NDPrefsSet(@"commbuttons", list);
    [self reloadSpecifiers];
}

@end

#pragma mark - 按钮样式编辑

@implementation NDButtonEditorController {
    NSMutableDictionary *_btn;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.index = [[self.specifier propertyForKey:@"index"] integerValue];
    NSArray *list = nd_normalize_buttons(NDPref(@"commbuttons", nd_default_dock_buttons()));
    if (self.index < (NSInteger)list.count)
        _btn = [list[self.index] mutableCopy];
    else
        _btn = [@{} mutableCopy];
    self.title = _btn[@"title"] ?: @"按钮";
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemSave target:self action:@selector(save)];
}

- (void)save {
    NSMutableArray *list = [nd_normalize_buttons(NDPref(@"commbuttons", nd_default_dock_buttons())) mutableCopy];
    if (self.index < (NSInteger)list.count) list[self.index] = _btn;
    else [list addObject:_btn];
    NDPrefsSet(@"commbuttons", list);
    [self.navigationController popViewControllerAnimated:YES];
}

- (id)specifiers {
    NSMutableArray *s = [NSMutableArray array];

    PSSpecifier *g0 = [PSSpecifier emptyGroupSpecifier];
    [s addObject:g0];
    [s addObject:[self choiceCell:@"按钮类型" key:@"btntype"
                          options:@[@"文本分组", @"快捷操作", @"打开应用", @"不使用"]
                          values:@[@0, @1, @2, @4]]];
    [s addObject:[self choiceCell:@"选择快捷键" key:@"action"
                          options:@[@"标记", @"光标左移", @"光标右移", @"复制", @"剪切", @"粘贴",
                                    @"删除", @"清空", @"关闭键盘", @"撤销", @"重做", @"选择所有",
                                    @"输入法", @"听写", @"换行", @"翻译", @"文本开始", @"文本结尾",
                                    @"全选"]
                          values:@[@1010, @1004, @1005, @1006, @1009, @1007,
                                   @1008, @1013, @1014, @1001, @1002, @1019,
                                   @1011, @1012, @1015, @1016, @1017, @1018, @1019]]];
    [s addObject:[self editTextCell:@"标题" key:@"title"]];
    [s addObject:[self choiceCell:@"图标类型" key:@"icontype"
                          options:@[@"不使用", @"符号图标", @"PNG图标"]
                          values:@[@0, @1, @2]]];
    [s addObject:[self editTextCell:@"图标名字" key:@"icontext"]];

    PSSpecifier *g1 = [PSSpecifier emptyGroupSpecifier];
    [g1 setProperty:@"宽度/高度/圆角/字号/颜色均为单个按钮覆盖样式。" forKey:@"footerText"];
    [s addObject:g1];
    [s addObject:[self numCell:@"宽度" key:@"width" def:@44]];
    [s addObject:[self numCell:@"高度" key:@"height" def:@40]];
    [s addObject:[self numCell:@"圆角半径" key:@"cradius" def:@5]];
    [s addObject:[self numCell:@"图标大小" key:@"sbiconsize" def:@18]];
    [s addObject:[self numCell:@"标题字体大小" key:@"fontsize" def:@12]];
    [s addObject:[self switchCell:@"标题使用粗体" key:@"boldfont" def:@NO]];
    [s addObject:[self editTextCell:@"背景颜色" key:@"bgcolor"]];
    [s addObject:[self numCell:@"背景颜色透明度" key:@"transparency" def:@1]];

    PSSpecifier *g2 = [PSSpecifier emptyGroupSpecifier];
    [s addObject:g2];
    PSSpecifier *del = [PSSpecifier preferenceSpecifierNamed:@"删除此按钮"
                                                       target:self set:nil get:nil detail:nil
                                                         cell:PSButtonCell edit:nil];
    NDSetSpecifierAction(del, @selector(deleteButton));
    [s addObject:del];

    _specifiers = s;
    return _specifiers;
}

- (void)deleteButton {
    NSMutableArray *list = [nd_normalize_buttons(NDPref(@"commbuttons", nd_default_dock_buttons())) mutableCopy];
    if (self.index < (NSInteger)list.count) [list removeObjectAtIndex:self.index];
    NDPrefsSet(@"commbuttons", list);
    [self.navigationController popViewControllerAnimated:YES];
}

- (PSSpecifier *)editTextCell:(NSString *)name key:(NSString *)key {
    PSSpecifier *sp = [PSSpecifier preferenceSpecifierNamed:name target:self
                                                        set:@selector(setBtnValue:specifier:)
                                                        get:@selector(getBtnValue:)
                                                     detail:nil cell:PSEditTextCell edit:nil];
    [sp setProperty:key forKey:@"ndkey"];
    return sp;
}

- (PSSpecifier *)numCell:(NSString *)name key:(NSString *)key def:(id)def {
    PSSpecifier *sp = [PSSpecifier preferenceSpecifierNamed:name target:self
                                                        set:@selector(setBtnValue:specifier:)
                                                        get:@selector(getBtnValue:)
                                                     detail:nil cell:PSEditTextCell edit:nil];
    [sp setProperty:key forKey:@"ndkey"];
    [sp setProperty:def forKey:@"default"];
    [sp setProperty:@(UIKeyboardTypeDecimalPad) forKey:@"keyboardType"];
    return sp;
}

- (PSSpecifier *)switchCell:(NSString *)name key:(NSString *)key def:(id)def {
    PSSpecifier *sp = [PSSpecifier preferenceSpecifierNamed:name target:self
                                                        set:@selector(setBtnValue:specifier:)
                                                        get:@selector(getBtnValue:)
                                                     detail:nil cell:PSSwitchCell edit:nil];
    [sp setProperty:key forKey:@"ndkey"];
    [sp setProperty:def forKey:@"default"];
    return sp;
}

- (PSSpecifier *)choiceCell:(NSString *)name key:(NSString *)key options:(NSArray *)opts values:(NSArray *)vals {
    PSSpecifier *sp = [PSSpecifier preferenceSpecifierNamed:name target:self
                                                        set:@selector(setBtnValue:specifier:)
                                                        get:@selector(getBtnValue:)
                                                     detail:nil cell:PSLinkListCell edit:nil];
    [sp setProperty:@(0) forKey:@"default"];
    [sp setProperty:key forKey:@"ndkey"];
    [sp setProperty:opts forKey:@"titles"];
    [sp setProperty:vals forKey:@"values"];
    [sp setProperty:@"PSListItemsController" forKey:@"detail"];
    [sp setProperty:@YES forKey:@"isController"];
    [sp setProperty:@{@"titles": opts, @"values": vals} forKey:@"ndChoice"];
    return sp;
}

- (id)getBtnValue:(PSSpecifier *)sp {
    NSString *key = [sp propertyForKey:@"ndkey"];
    if ([key isEqualToString:@"action"]) {
        NSInteger tag = [_btn[@"hotkeytype"][@"tag"] integerValue];
        return @(tag ?: 1006);
    }
    id v = _btn[key];
    return v ?: [sp propertyForKey:@"default"] ?: @"";
}

- (void)setBtnValue:(id)value specifier:(PSSpecifier *)sp {
    NSString *key = [sp propertyForKey:@"ndkey"];
    if ([key isEqualToString:@"action"]) {
        NSInteger tag = [value integerValue];
        _btn[@"hotkeytype"] = @{@"name": nd_name_for_tag(tag), @"tag": @(tag), @"visible": @1};
        return;
    }
    if ([key isEqualToString:@"btntype"] || [key isEqualToString:@"icontype"]) {
        // PSLinkList 会回传索引
        _btn[key] = @([value integerValue]);
        return;
    }
    _btn[key] = value;
}

@end

#pragma mark - 选项列表（简单版）

@implementation NDChoiceController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = self.conf[@"key"];
}

- (id)specifiers {
    NSMutableArray *s = [NSMutableArray array];
    NSArray *titles = self.conf[@"titles"];
    for (NSString *t in titles) {
        PSSpecifier *sp = [PSSpecifier preferenceSpecifierNamed:t target:self
                                                            set:nil get:nil detail:nil
                                                             cell:PSListItemCell edit:nil];
        [s addObject:sp];
    }
    _specifiers = s;
    return _specifiers;
}

@end

#pragma mark - 常用语分组

@implementation NDGroupsController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"常用语分组";
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(addGroup)];
}

- (id)specifiers {
    NSMutableArray *s = [NSMutableArray array];
    NSArray *groups = [[NDStore shared] groups];
    for (NSInteger i = 0; i < (NSInteger)groups.count; i++) {
        NDGroup *g = groups[i];
        PSSpecifier *sp = [PSSpecifier preferenceSpecifierNamed:g.name target:self
                                                            set:nil get:nil detail:nil
                                                             cell:PSLinkCell edit:nil];
        [sp setProperty:@"NDPhrasesController" forKey:@"detail"];
        [sp setProperty:@YES forKey:@"isController"];
        [sp setProperty:@(i) forKey:@"gindex"];
        [sp setProperty:[NSString stringWithFormat:@"%lu 条", (unsigned long)g.items.count] forKey:@"value"];
        [s addObject:sp];
    }
    _specifiers = s;
    return _specifiers;
}

- (void)addGroup {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"添加一个新的分组"
                                                                message:nil
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.placeholder = @"请输入一个名字"; }];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [ac addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        NSString *name = ac.textFields.firstObject.text;
        if (!name.length) return;
        NDGroup *g = [NDGroup new];
        g.name = name;
        g.tag = (NSInteger)([[NSDate date] timeIntervalSince1970]) % 100000 + 3000;
        g.visible = YES;
        g.items = [NSMutableArray array];
        [[NDStore shared] saveGroups:[[[NDStore shared] groups] arrayByAddingObject:g]];
        [self reloadSpecifiers];
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

@end

#pragma mark - 常用语条目

@implementation NDPhrasesController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(addPhrase)];
}

- (NDGroup *)group {
    NSArray *gs = [[NDStore shared] groups];
    if (self.gindex < (NSInteger)gs.count) return gs[self.gindex];
    return nil;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    self.gindex = [[self.specifier propertyForKey:@"gindex"] integerValue];
    self.title = [self group].name;
    [self reloadSpecifiers];
}

- (id)specifiers {
    NSMutableArray *s = [NSMutableArray array];
    NDGroup *g = [self group];
    for (NDPhrase *p in g.items) {
        PSSpecifier *sp = [PSSpecifier preferenceSpecifierNamed:(p.title.length ? p.title : p.text)
                                                         target:self set:nil get:nil detail:nil
                                                           cell:PSTitleValueCell edit:nil];
        [sp setProperty:p.text forKey:@"value"];
        [s addObject:sp];
    }
    _specifiers = s;
    return _specifiers;
}

- (void)addPhrase {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"添加一条"
                                                                message:@"标题（可选）"
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.placeholder = @"标题"; }];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.placeholder = @"内容"; }];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [ac addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        NSString *title = ac.textFields[0].text;
        NSString *text = ac.textFields[1].text;
        if (!text.length) return;
        NDGroup *g = [self group];
        NDPhrase *p = [NDPhrase new];
        p.title = title ?: @"";
        p.text = text;
        p.tag = (NSInteger)[[NSDate date] timeIntervalSince1970];
        [g.items addObject:p];
        [[NDStore shared] saveGroups:[[NDStore shared] groups]];
        [self reloadSpecifiers];
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

@end

#pragma mark - 菜单栏快捷键

@implementation NDShortcutsController

- (id)specifiers {
    NSMutableArray *s = [NSMutableArray array];
    NSArray *names = @[@"标记", @"光标左移", @"光标右移", @"复制", @"剪切", @"粘贴",
                       @"删除", @"清空", @"关闭键盘", @"撤销", @"重做", @"选择所有",
                       @"输入法", @"听写", @"换行", @"翻译", @"文本开始", @"文本结尾"];
    NSArray *tags = @[@1010, @1004, @1005, @1006, @1009, @1007, @1008, @1013,
                      @1014, @1001, @1002, @1019, @1011, @1012, @1015, @1016, @1017, @1018];
    NSArray *cur = NDPref(@"shortcutbuttons", @[]);
    for (NSInteger i = 0; i < (NSInteger)names.count; i++) {
        BOOL on = NO;
        for (id d in cur) if ([d isKindOfClass:[NSDictionary class]] && [d[@"tag"] integerValue] == [tags[i] integerValue]) on = YES;
        PSSpecifier *sp = [PSSpecifier preferenceSpecifierNamed:names[i] target:self
                                                            set:@selector(toggle:specifier:) get:@selector(state:)
                                                         detail:nil cell:PSSwitchCell edit:nil];
        [sp setProperty:tags[i] forKey:@"ndtag"];
        [sp setProperty:@(on) forKey:@"default"];
        [s addObject:sp];
    }
    PSSpecifier *g = [PSSpecifier emptyGroupSpecifier];
    [g setProperty:@"勾选的快捷键会出现在长按菜单中。" forKey:@"footerText"];
    [s addObject:g];
    _specifiers = s;
    return _specifiers;
}

- (id)state:(PSSpecifier *)sp {
    NSInteger tag = [[sp propertyForKey:@"ndtag"] integerValue];
    for (id d in NDPref(@"shortcutbuttons", @[]))
        if ([d isKindOfClass:[NSDictionary class]] && [d[@"tag"] integerValue] == tag) return @YES;
    return @NO;
}

- (void)toggle:(id)value specifier:(PSSpecifier *)sp {
    NSInteger tag = [[sp propertyForKey:@"ndtag"] integerValue];
    NSMutableArray *cur = [NDPref(@"shortcutbuttons", @[]) mutableCopy];
    NSMutableArray *out = [NSMutableArray array];
    BOOL existed = NO;
    for (id d in cur) {
        if ([d isKindOfClass:[NSDictionary class]] && [d[@"tag"] integerValue] == tag) { existed = YES; continue; }
        [out addObject:d];
    }
    if (!existed && [value boolValue])
        [out addObject:@{@"name": sp.name ?: @"", @"tag": @(tag), @"visible": @1}];
    NDPrefsSet(@"shortcutbuttons", out);
}

@end
