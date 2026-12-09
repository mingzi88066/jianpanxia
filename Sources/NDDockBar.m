//
//  NDDockBar.m
//  NiceDock
//
//  Dock 栏（键盘底部一排/多排按钮）+ 常用语 / 剪贴板历史 面板
//

#import "NDDockBar.h"
#import "NDActions.h"
#import "NDStore.h"
#import "NDCommon.h"
#import <QuartzCore/QuartzCore.h>

static const CGFloat kNDRowSpacing = 6.0;
static const CGFloat kNDColSpacing = 6.0;
static const CGFloat kNDSideInset  = 6.0;

#pragma mark - 单个按钮

@interface NDDockButtonView : UIControl

- (void)configureWith:(NSDictionary *)dict;

@property (nonatomic, strong) NSDictionary *dict;
@property (nonatomic, strong) UIView *bgView;
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *titleLabel;

@end

@implementation NDDockButtonView {
    BOOL _highlighted;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _bgView = [[UIView alloc] initWithFrame:self.bounds];
        _bgView.userInteractionEnabled = NO;
        _bgView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self addSubview:_bgView];

        _iconView = [[UIImageView alloc] initWithFrame:self.bounds];
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        _iconView.userInteractionEnabled = NO;
        [self addSubview:_iconView];

        _titleLabel = [[UILabel alloc] initWithFrame:self.bounds];
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        _titleLabel.userInteractionEnabled = NO;
        _titleLabel.adjustsFontSizeToFitWidth = YES;
        _titleLabel.minimumScaleFactor = 0.6;
        [self addSubview:_titleLabel];
    }
    return self;
}

- (void)configureWith:(NSDictionary *)dict {
    self.dict = dict;
    NDSettings *st = [NDSettings shared];

    UIColor *bg = NDColorFromString(dict[@"bgcolor"], st.btnBgColor);
    CGFloat alpha = dict[@"transparency"] ? [dict[@"transparency"] doubleValue] : st.btnBgAlpha;
    if (alpha < 0) alpha = 1.0;
    if (alpha > 1.0) alpha = 1.0;

    CGFloat radius = dict[@"cradius"] ? [dict[@"cradius"] doubleValue] : st.btnRadius;
    self.bgView.backgroundColor = [bg colorWithAlphaComponent:alpha];
    self.bgView.layer.cornerRadius = radius;
    if (@available(iOS 13.0, *)) {
        self.bgView.layer.cornerCurve = kCACornerCurveContinuous;
    }

    UIColor *bd = NDColorFromString(dict[@"bdcolor"], nil);
    if (bd) {
        self.bgView.layer.borderWidth = 0.5;
        self.bgView.layer.borderColor = bd.CGColor;
    }

    // ---- 图标 ----
    NSInteger icontype = dict[@"icontype"] ? [dict[@"icontype"] integerValue] : NDIconTypeSymbol;
    NSString *iconName = dict[@"icontext"];
    NSDictionary *hk = dict[@"hotkeytype"];
    if (!iconName.length) iconName = hk[@"img"];

    UIImage *img = nil;
    if (icontype == NDIconTypeSymbol && iconName.length) {
        img = [UIImage systemImageNamed:iconName];
        if (!img) img = [UIImage systemImageNamed:@"questionmark.square.dashed"];
    } else if (icontype == NDIconTypePNG && iconName.length) {
        NSString *p = [NSString stringWithFormat:@"/var/mobile/Library/NiceiOS/NiceLogX/icons/%@", iconName];
        img = [UIImage imageWithContentsOfFile:p];
    }

    CGFloat iconSize = dict[@"sbiconsize"] ? [dict[@"sbiconsize"] doubleValue] : st.btnIconSize;

    // 图标颜色：0 = 保持原色，1 = 黑白自适应，2 = 自定义
    NSInteger ct = dict[@"iconcolortp"] ? [dict[@"iconcolortp"] integerValue] : 1;
    if (img) {
        if (ct == 0) img = [img imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
        else if (ct == 1) img = [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        else img = [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        self.iconView.image = img;
        self.iconView.tintColor = (ct == 2) ? NDColorFromString(dict[@"iconcolorvalue"], st.btnTextColor)
                                            : st.btnTextColor;
    } else {
        self.iconView.image = nil;
    }

    // ---- 文本 ----
    NSString *title = dict[@"title"] ?: hk[@"name"] ?: @"";
    self.titleLabel.text = title;
    CGFloat fs = dict[@"fontsize"] ? [dict[@"fontsize"] doubleValue] : st.btnFontSize;
    BOOL bold = dict[@"boldfont"] ? [dict[@"boldfont"] boolValue] : st.btnBoldFont;
    self.titleLabel.font = bold ? [UIFont boldSystemFontOfSize:fs] : [UIFont systemFontOfSize:fs];
    self.titleLabel.textColor = NDColorFromString(dict[@"textcolor"], st.btnTextColor);

    // ---- 图标/文本排布 ----
    CGRect b = self.bounds;
    CGFloat inset = 4;
    if (img && title.length) {
        self.iconView.frame = CGRectMake(0, 0, iconSize, iconSize);
        self.iconView.center = CGPointMake(b.size.width / 2, (b.size.height - fs) / 2 - 2);
        self.titleLabel.frame = CGRectMake(inset, b.size.height - fs - inset,
                                           b.size.width - inset * 2, fs + 2);
    } else if (img) {
        self.iconView.frame = CGRectMake((b.size.width - iconSize) / 2,
                                         (b.size.height - iconSize) / 2, iconSize, iconSize);
        self.titleLabel.frame = CGRectZero;
    } else {
        self.iconView.frame = CGRectZero;
        self.titleLabel.frame = CGRectInset(b, inset, inset);
    }
    [self bringSubviewToFront:self.iconView];
    [self bringSubviewToFront:self.titleLabel];
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    _highlighted = highlighted;
    [UIView animateWithDuration:0.12 animations:^{
        self.bgView.alpha = highlighted ? 0.55 : 1.0;
        self.transform = highlighted ? CGAffineTransformMakeScale(0.95, 0.95) : CGAffineTransformIdentity;
    }];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.dict) [self configureWith:self.dict];
}

@end

#pragma mark - 面板（常用语 / 历史）

@class NDPanelView;

@interface NDPanelCell : UICollectionViewCell
@property (nonatomic, strong) UIView *bgView;
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subLabel;
- (void)configureWith:(NSString *)title sub:(NSString *)sub icon:(UIImage *)icon;
@end

@implementation NDPanelCell
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _bgView = [[UIView alloc] initWithFrame:self.contentView.bounds];
        _bgView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _bgView.backgroundColor = [UIColor secondarySystemBackgroundColor];
        _bgView.layer.cornerRadius = 8;
        [self.contentView addSubview:_bgView];

        _iconView = [[UIImageView alloc] initWithFrame:CGRectMake(8, 8, 18, 18)];
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        [self.contentView addSubview:_iconView];

        _titleLabel = [[UILabel alloc] initWithFrame:CGRectMake(30, 6, frame.size.width - 36, 18)];
        _titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
        _titleLabel.numberOfLines = 2;
        [self.contentView addSubview:_titleLabel];

        _subLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, frame.size.height - 18, frame.size.width - 16, 12)];
        _subLabel.font = [UIFont systemFontOfSize:10];
        _subLabel.textColor = [UIColor secondaryLabelColor];
        [self.contentView addSubview:_subLabel];
    }
    return self;
}
- (void)configureWith:(NSString *)title sub:(NSString *)sub icon:(UIImage *)icon {
    self.titleLabel.text = title;
    self.subLabel.text = sub;
    self.iconView.image = icon;
    [self layoutSubviews];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect b = self.contentView.bounds;
    self.bgView.frame = b;
    self.iconView.frame = CGRectMake(8, 8, 16, 16);
    self.titleLabel.frame = CGRectMake(28, 6, b.size.width - 36, 30);
    self.subLabel.frame = CGRectMake(8, b.size.height - 16, b.size.width - 16, 12);
}
@end

@interface NDPanelView : UIView <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout>
@property (nonatomic, copy) void (^onPick)(NSString *text);
@property (nonatomic, copy) void (^onDelete)(NSInteger idx);
@property (nonatomic, assign) BOOL isHistory;
- (instancetype)initWithTitle:(NSString *)title;
- (void)setPhrases:(NSArray<NDPhrase *> *)phrases;
- (void)setHistoryItems:(NSArray<NDHistoryItem *> *)items;
- (void)showInView:(UIView *)host above:(CGRect)anchor;
- (void)dismiss;
@end

@implementation NDPanelView {
    UILabel *_titleLabel;
    UIView *_header;
    UICollectionView *_cv;
    NSArray *_data;
    BOOL _shown;
}

- (instancetype)initWithTitle:(NSString *)title {
    if ((self = [super initWithFrame:CGRectZero])) {
        self.backgroundColor = [UIColor clearColor];

        UIBlurEffect *eff = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial];
        UIVisualEffectView *blur = [[UIVisualEffectView alloc] initWithEffect:eff];
        blur.layer.cornerRadius = 14;
        blur.clipsToBounds = YES;
        blur.frame = self.bounds;
        blur.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self addSubview:blur];

        _header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 0, 40)];
        _header.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        [self addSubview:_header];

        _titleLabel = [[UILabel alloc] initWithFrame:CGRectMake(14, 8, 240, 24)];
        _titleLabel.font = [UIFont boldSystemFontOfSize:15];
        _titleLabel.text = title;
        [_header addSubview:_titleLabel];

        UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
        close.frame = CGRectMake(0, 0, 44, 40);
        [close setImage:[UIImage systemImageNamed:@"xmark.circle.fill"] forState:UIControlStateNormal];
        close.tintColor = [UIColor secondaryLabelColor];
        [close addTarget:self action:@selector(dismiss) forControlEvents:UIControlEventTouchUpInside];
        [_header addSubview:close];

        UICollectionViewFlowLayout *lo = [UICollectionViewFlowLayout new];
        lo.minimumLineSpacing = 6;
        lo.minimumInteritemSpacing = 6;
        CGFloat cols = MAX(1, [NDSettings shared].historyColumns);
        CGFloat w = ([UIScreen mainScreen].bounds.size.width - 28 - (cols - 1) * 6) / cols;
        lo.itemSize = CGSizeMake(w, 46);
        lo.sectionInset = UIEdgeInsetsMake(4, 14, 14, 14);

        _cv = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:lo];
        _cv.backgroundColor = [UIColor clearColor];
        _cv.dataSource = self;
        _cv.delegate = self;
        _cv.alwaysBounceVertical = YES;
        [_cv registerClass:[NDPanelCell class] forCellWithReuseIdentifier:@"cell"];
        [self addSubview:_cv];
    }
    return self;
}

- (void)setPhrases:(NSArray<NDPhrase *> *)phrases { _data = phrases; self.isHistory = NO; [_cv reloadData]; }
- (void)setHistoryItems:(NSArray<NDHistoryItem *> *)items { _data = items; self.isHistory = YES; [_cv reloadData]; }

- (void)showInView:(UIView *)host above:(CGRect)anchor {
    CGFloat W = [UIScreen mainScreen].bounds.size.width;
    CGFloat maxH = host.bounds.size.height * 0.5;
    CGFloat h = MIN(maxH, 40 + MAX(1, ceil(_data.count / (double)MAX(1, [NDSettings shared].historyColumns)) *
                                   (46 + 6)) + 20);
    self.frame = CGRectMake(8, CGRectGetMinY(anchor) - h - 8, W - 16, h);
    _header.frame = CGRectMake(0, 0, self.bounds.size.width, 40);
    _titleLabel.frame = CGRectMake(14, 8, self.bounds.size.width - 70, 24);
    [_header.subviews.lastObject setFrame:CGRectMake(self.bounds.size.width - 48, 0, 44, 40)];
    _cv.frame = CGRectMake(0, 40, self.bounds.size.width, h - 40);

    if (!self.superview) [host addSubview:self];
    self.alpha = 0;
    self.transform = CGAffineTransformMakeTranslation(0, 12);
    [UIView animateWithDuration:0.22 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        self.alpha = 1;
        self.transform = CGAffineTransformIdentity;
    } completion:nil];
    _shown = YES;
}

- (void)dismiss {
    if (!_shown) return;
    _shown = NO;
    [UIView animateWithDuration:0.16 animations:^{
        self.alpha = 0;
        self.transform = CGAffineTransformMakeTranslation(0, 8);
    } completion:^(BOOL f) {
        [self removeFromSuperview];
    }];
}

- (NSInteger)collectionView:(UICollectionView *)cv numberOfItemsInSection:(NSInteger)s {
    return _data.count;
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)cv cellForItemAtIndexPath:(NSIndexPath *)ip {
    NDPanelCell *cell = [cv dequeueReusableCellWithReuseIdentifier:@"cell" forIndexPath:ip];
    id obj = _data[ip.item];
    UIImage *icon = nil;
    if (self.isHistory) {
        NDHistoryItem *it = obj;
        cell.bgView.backgroundColor = [UIColor secondarySystemBackgroundColor];
        cell.titleLabel.text = it.text;
        cell.subLabel.text = [NSString stringWithFormat:@"%@  %@", it.app ?: @"", [self dateString:it.date]];
        icon = [NDPanelView iconForBundle:it.app];
        [cell configureWith:it.text sub:[NSString stringWithFormat:@"%@  %@", it.app ?: @"", [self dateString:it.date]] icon:icon];
    } else {
        NDPhrase *p = obj;
        cell.titleLabel.text = p.title.length ? p.title : p.text;
        cell.subLabel.text = p.text;
        [cell configureWith:(p.title.length ? p.title : p.text) sub:p.text icon:nil];
    }
    return cell;
}

- (void)collectionView:(UICollectionView *)cv didSelectItemAtIndexPath:(NSIndexPath *)ip {
    id obj = _data[ip.item];
    NSString *text = self.isHistory ? ((NDHistoryItem *)obj).text : ((NDPhrase *)obj).text;
    if (self.onPick && text.length) self.onPick(text);
    [self dismiss];
}

- (NSString *)dateString:(NSTimeInterval)ts {
    NSDate *d = [NSDate dateWithTimeIntervalSince1970:ts];
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDateFormatter *f = [NSDateFormatter new];
    if ([cal isDateInToday:d]) f.dateFormat = @"HH:mm";
    else if ([cal isDateInYesterday:d]) f.dateFormat = @"昨天 HH:mm";
    else f.dateFormat = @"MM-dd HH:mm";
    return [f stringFromDate:d];
}

+ (UIImage *)iconForBundle:(NSString *)bid {
    if (!bid.length) return [UIImage systemImageNamed:@"app"];
    Class lsCls = NSClassFromString(@"LSApplicationProxy");
    id proxy = [lsCls performSelector:@selector(applicationProxyForIdentifier:) withObject:bid];
    if (proxy) {
        NSURL *url = nil;
        @try { url = [proxy valueForKey:@"bundleURL"]; } @catch (__unused NSException *e) {}
        if ([url isKindOfClass:[NSURL class]]) {
            NSBundle *b = [NSBundle bundleWithURL:url];
            NSString *n = [b objectForInfoDictionaryKey:@"CFBundleIconFile"];
            if (n.length) {
                NSString *p = [url.path stringByAppendingPathComponent:n];
                UIImage *img = [UIImage imageWithContentsOfFile:p];
                if (img) return img;
            }
        }
    }
    return [UIImage systemImageNamed:@"app"];
}
@end

#pragma mark - Dock 栏

@implementation NDDockBar {
    NSMutableArray<NDDockButtonView *> *_buttons;
    NDPanelView *_panel;
    CGFloat _contentHeight;
}

- (instancetype)initWithDockView:(UIView *)dock {
    if ((self = [super initWithFrame:CGRectZero])) {
        self.dockView = dock;
        self.backgroundColor = [UIColor clearColor];
        self.showsHorizontalScrollIndicator = NO;
        self.showsVerticalScrollIndicator = NO;
        self.alwaysBounceVertical = NO;
        self.scrollEnabled = NO;        // 只当容器用，不拦截键盘的触摸
        self.clipsToBounds = NO;
        _buttons = [NSMutableArray array];
        [self reloadData];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(onPrefsChanged)
                                                     name:@"NDSettingsChanged"
                                                   object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)onPrefsChanged {
    [[NDSettings shared] reload];
    [self reloadData];
}

- (void)reloadData {
    for (NDDockButtonView *b in _buttons) [b removeFromSuperview];
    [_buttons removeAllObjects];

    NSArray *list = [NDSettings shared].dockButtons;
    for (NSDictionary *d in list) {
        // btntype = 4 是「不使用」，直接不画
        if ([d[@"btntype"] integerValue] == NDButtonTypeNone) continue;
        if ([d[@"visible"] respondsToSelector:@selector(boolValue)] && ![d[@"visible"] boolValue]) continue;
        NDDockButtonView *b = [[NDDockButtonView alloc] initWithFrame:CGRectZero];
        [b configureWith:d];
        [b addTarget:self action:@selector(tapButton:) forControlEvents:UIControlEventTouchUpInside];
        UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc]
                                            initWithTarget:self action:@selector(longPressButton:)];
        lp.minimumPressDuration = 0.45;
        [b addGestureRecognizer:lp];
        [self addSubview:b];
        [_buttons addObject:b];
    }
    [self setNeedsLayout];
}

- (CGFloat)desiredHeight { return _contentHeight; }

- (CGSize)sizeForButton:(NDDockButtonView *)b {
    NDSettings *st = [NDSettings shared];
    NSDictionary *d = b.dict;
    CGFloat w = d[@"width"] ? [d[@"width"] doubleValue] : st.btnWidth;
    CGFloat h = d[@"height"] ? [d[@"height"] doubleValue] : st.btnHeight;
    if (!st.btnKeepWidth && w < 30) w = 30;
    return CGSizeMake(w, h);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width;
    CGFloat x = kNDSideInset;
    CGFloat y = 0;
    CGFloat rowH = 0;
    CGFloat totalW = 0;

    // 先算总宽，用于居中
    NSMutableArray<NSValue *> *sizes = [NSMutableArray array];
    for (NDDockButtonView *b in _buttons) {
        CGSize s = [self sizeForButton:b];
        [sizes addObject:[NSValue valueWithCGSize:s]];
        totalW += s.width + kNDColSpacing;
    }
    if (_buttons.count) totalW -= kNDColSpacing;

    if (totalW <= W && _buttons.count) {
        x = MAX(kNDSideInset, (W - totalW) / 2) + [NDSettings shared].groupOffsetX;
    }

    CGFloat startX = x;
    for (NSInteger i = 0; i < _buttons.count; i++) {
        NDDockButtonView *b = _buttons[i];
        CGSize s = [sizes[i] CGSizeValue];
        if (x + s.width > W - kNDSideInset && x > kNDSideInset) {
            x = startX;
            y += rowH + kNDRowSpacing;
            rowH = 0;
        }
        b.frame = CGRectMake(x, y, s.width, s.height);
        rowH = MAX(rowH, s.height);
        x += s.width + kNDColSpacing;
    }
    _contentHeight = _buttons.count ? y + rowH : 0;
    self.contentSize = CGSizeMake(W, _contentHeight);
}

#pragma mark - 交互

- (void)tapButton:(NDDockButtonView *)b {
    NSDictionary *d = b.dict;
    NSInteger btntype = [d[@"btntype"] integerValue];

    if (btntype == NDButtonTypeGroup) {
        [self presentGroupForButton:d host:b];
        return;
    }
    [NDActions perform:d hostView:self];
}

- (void)longPressButton:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    NDDockButtonView *b = (NDDockButtonView *)g.view;
    NSDictionary *d = b.dict;
    if ([d[@"btntype"] integerValue] == NDButtonTypeGroup) {
        [self presentGroupForButton:d host:b];
        return;
    }
    // 长按快捷操作 = 复制其标题? 原版长按为编辑; 这里给出菜单
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:d[@"title"] ?: @"按钮"
                                                                message:nil
                                                         preferredStyle:UIAlertControllerStyleActionSheet];
    [ac addAction:[UIAlertAction actionWithTitle:@"执行" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [NDActions perform:d hostView:self];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    UIViewController *vc = [self nd_topViewController];
    if (vc) {
        ac.popoverPresentationController.sourceView = b;
        ac.popoverPresentationController.sourceRect = b.bounds;
        [vc presentViewController:ac animated:YES completion:nil];
    }
}

- (UIViewController *)nd_topViewController {
    UIWindow *w = nil;
    for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
        if ([sc isKindOfClass:[UIWindowScene class]] && sc.activationState == UISceneActivationStateForegroundActive) {
            for (UIWindow *win in ((UIWindowScene *)sc).windows) if (win.isKeyWindow) { w = win; break; }
        }
    }
    UIViewController *vc = w.rootViewController;
    while (vc.presentedViewController) vc = vc.presentedViewController;
    return vc;
}

- (void)presentGroupForButton:(NSDictionary *)d host:(UIView *)b {
    NSString *gname = d[@"title"] ?: @"";
    NSInteger gtag = [d[@"grouptag"] integerValue];

    [_panel dismiss];               // 上一次的面板先收掉，避免叠在一起
    [[NDStore shared] reloadGroups];  // 设置里刚改过分组，要读最新的

    NDGroup *g = gtag ? [[NDStore shared] groupWithTag:gtag] : nil;
    if (!g) g = [[NDStore shared] groupWithName:gname];

    BOOL isHistory = [gname isEqualToString:@"历史"] || (g && [g.name isEqualToString:@"历史"]);
    if (!g && !isHistory) return;

    _panel = [[NDPanelView alloc] initWithTitle:gname];
    _panel.onPick = ^(NSString *text) {
        [NDActions insertText:text];
    };
    if (isHistory) {
        [_panel setHistoryItems:[[NDStore shared] history]];
    } else {
        [_panel setPhrases:g.items];
    }

    UIView *host = self.superview ?: self.dockView ?: self;
    CGRect anchor = [self convertRect:self.bounds toView:host];
    [_panel showInView:host above:anchor];
}

@end

#pragma mark - 管理器

@implementation NDDockManager {
    NDDockBar *_bar;
    __weak UIView *_dockView;
}

+ (instancetype)shared {
    static NDDockManager *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [NDDockManager new]; });
    return s;
}

- (void)attachToDockView:(UIView *)dock {
    if (!dock) return;
    NDLog(@"attach dock=%@ frame=%@ super=%@",
          NSStringFromClass([dock class]), NSStringFromCGRect(dock.frame),
          NSStringFromClass([dock.superview class]));
    _dockView = dock;

    if (![NDSettings shared].enabled) {
        [self detach];
        return;
    }

    if (!_bar || _bar.superview != dock) {
        [_bar removeFromSuperview];
        _bar = [[NDDockBar alloc] initWithDockView:dock];
        [dock addSubview:_bar];
    } else {
        [_bar reloadData];
    }

    // dock 只有一行的高度（约 45pt），两排按钮会往上溢出；
    // 把 dock 及其上两级容器的裁剪关掉，按钮才不会被切掉。
    UIView *v = dock;
    for (NSInteger i = 0; i < 3 && v; i++) {
        v.clipsToBounds = NO;
        v = v.superview;
    }

    [self hideSystemDockItems:dock];
    [self relayout];
}

- (void)detach {
    [_bar removeFromSuperview];
    _bar = nil;
}

- (BOOL)isAttached {
    return (_bar.superview != nil);
}

// 走原版 -getkeyboarddockview 的同一条路：
// UIRemoteKeyboardWindow -> rootViewController.bottomEdgeView -> 找 *KeyboardDockView*
- (UIView *)findDockView {
    Class winCls = NSClassFromString(@"UIRemoteKeyboardWindow");
    if (!winCls) return nil;

    SEL sel = @selector(remoteKeyboardWindowForScreen:create:);
    UIWindow *win = nil;
    if ([winCls respondsToSelector:sel]) {
        typedef UIWindow *(*Fn)(id, SEL, UIScreen *, BOOL);
        Fn fn = (Fn)[winCls methodForSelector:sel];
        if (fn) win = fn(winCls, sel, [UIScreen mainScreen], NO);
    }
    if (!win) {
        for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
            if (![sc isKindOfClass:[UIWindowScene class]]) continue;
            for (UIWindow *w in ((UIWindowScene *)sc).windows)
                if ([NSStringFromClass([w class]) isEqualToString:@"UIRemoteKeyboardWindow"]) { win = w; break; }
            if (win) break;
        }
    }
    if (!win) return nil;

    UIViewController *rvc = win.rootViewController;
    UIView *edge = nil;
    SEL bsel = @selector(bottomEdgeView);
    if ([rvc respondsToSelector:bsel]) {
        typedef id (*EdgeFn)(id, SEL);
        EdgeFn ef = (EdgeFn)[rvc methodForSelector:bsel];
        if (ef) edge = ef(rvc, bsel);
    }
    if (!edge) edge = rvc.view;

    for (UIView *v in edge.subviews) {
        if ([NSStringFromClass([v class]) containsString:@"KeyboardDockView"]) {
            NDLog(@"findDockView -> %@ frame=%@ edge=%@", NSStringFromClass([v class]),
                  NSStringFromCGRect(v.frame), NSStringFromClass([edge class]));
            return v;
        }
    }
    NSMutableString *kids = [NSMutableString string];
    for (UIView *v in edge.subviews)
        [kids appendFormat:@"%@ ", NSStringFromClass([v class])];
    NDLog(@"findDockView: 未找到 DockView, edge=%@ frame=%@ subs=[%@]",
          NSStringFromClass([edge class]), NSStringFromCGRect(edge.frame), kids);
    // 找不到就退回 bottomEdgeView 本身（高度差不多，位置一样在键盘下沿）
    return edge;
}

- (void)attachIfNeeded {
    if (![NDSettings shared].enabled) {
        [self detach];
        return;
    }
    if ([self isAttached]) return;
    UIView *dock = [self findDockView];
    if (dock) [self attachToDockView:dock];
    else {
        static NSTimeInterval lastMiss = 0;
        NSTimeInterval nowMiss = [NSDate timeIntervalSinceReferenceDate];
        if (nowMiss - lastMiss > 5) {
            lastMiss = nowMiss;
            NDLog(@"attachIfNeeded: 本进程找不到键盘窗口 bid=%@",
                  [[NSBundle mainBundle] bundleIdentifier]);
        }
    }
}

- (void)relayout {
    if (!_bar.superview) return;
    UIView *dock = _bar.dockView;
    CGRect db = dock.bounds;
    if (db.size.width <= 0) return;

    // 先按当前宽度排一次，得到所需高度
    _bar.frame = CGRectMake(0, 0, db.size.width, MAX(db.size.height, 10));
    [_bar setNeedsLayout];
    [_bar layoutIfNeeded];

    CGFloat barH = MAX(_bar.desiredHeight, 1);
    static NSTimeInterval lastR = 0;
    NSTimeInterval nowR = [NSDate timeIntervalSinceReferenceDate];
    if (nowR - lastR > 1.0) {
        lastR = nowR;
        NDLog(@"relayout dock=%@ db=%@ barH=%.1f", NSStringFromClass([dock class]),
              NSStringFromCGRect(db), barH);
    }
    CGFloat offY = [NDSettings shared].groupOffsetY;
    // 默认贴在 dock 区底部，可上下位移 (groupoffsety)
    CGFloat y = db.size.height - barH + offY;
    _bar.frame = CGRectMake(0, y, db.size.width, barH);
    [_bar setNeedsLayout];
    [_bar layoutIfNeeded];
}

- (void)hideSystemDockItems:(UIView *)dock {
    if (![NDSettings shared].hideEarthMic) return;
    for (UIView *v in dock.subviews) {
        if (v == _bar) continue;
        NSString *cn = NSStringFromClass([v class]);
        if ([cn containsString:@"DockItem"] || [cn containsString:@"Button"]) {
            v.hidden = YES;
            v.alpha = 0;
        }
    }
}

@end
