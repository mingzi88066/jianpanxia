//
//  NDSettings.h
//  NiceDock
//
//  与原版 NiceLogX 完全一致的设置域 (com.niceios.nicelogx13)，
//  因此可以直接复用原版已有的配置 / dockthemes.plist。
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#define ND_DOMAIN @"com.niceios.nicelogx13"
#define ND_PREF_CHANGED_NOTIFY "com.nicedock.prefschanged"

@interface NDSettings : NSObject

+ (instancetype)shared;

- (void)reload;

// ---- 总开关与键盘 ----
@property (nonatomic, readonly) BOOL enabled;            // commtextenable 开启常用语功能
@property (nonatomic, readonly) BOOL hideEarthMic;       // hideearthmic  隐藏地球和听写图标
@property (nonatomic, readonly) BOOL hideDictationPad;   // hidekeyboard  隐藏听写键盘图标
@property (nonatomic, readonly) BOOL popWhenSelect;      // popwhenselect 选择文本后退出选择界面
@property (nonatomic, readonly) BOOL vibrate;            // kbdvibration
@property (nonatomic, readonly) NSInteger vibrateMode;   // kbdvibrationmode

// ---- 布局 ----
@property (nonatomic, readonly) CGFloat groupOffsetX;    // groupoffsetx
@property (nonatomic, readonly) CGFloat groupOffsetY;    // groupoffsety
@property (nonatomic, readonly) NSInteger historyCounts; // historycounts
@property (nonatomic, readonly) NSInteger historyColumns;// textgroupitemcount

// ---- 剪贴板 ----
@property (nonatomic, readonly) BOOL watchClipboard;     // watchpsb
@property (nonatomic, readonly) BOOL continuity;         // 剪贴板接力
@property (nonatomic, readonly) NSArray *exceptApps;     // exceptcopyapps

// ---- 按钮样式 (tbs_*) ----
@property (nonatomic, readonly) CGFloat btnWidth;        // width
@property (nonatomic, readonly) CGFloat btnHeight;       // height
@property (nonatomic, readonly) CGFloat btnRadius;       // cradius
@property (nonatomic, readonly) CGFloat btnFontSize;     // fontsize
@property (nonatomic, readonly) CGFloat btnIconSize;     // sbiconsize
@property (nonatomic, readonly) CGFloat btnBgAlpha;      // transparency
@property (nonatomic, readonly) BOOL    btnBoldFont;     // boldfont
@property (nonatomic, readonly) BOOL    btnKeepWidth;    // keepwidth
@property (nonatomic, readonly) UIColor *btnBgColor;     // bgcolor  "颜色1/颜色2"
@property (nonatomic, readonly) UIColor *btnBorderColor; // bdcolor
@property (nonatomic, readonly) UIColor *btnTextColor;   // textcolor

// ---- 数据 ----
@property (nonatomic, readonly) NSArray *dockButtons;     // commbuttons  (dock 栏按钮数组)
@property (nonatomic, readonly) NSArray *shortcutButtons; // shortcutbuttons (菜单栏快捷键)

- (id)valueForKey:(NSString *)key def:(id)def;
- (BOOL)boolForKey:(NSString *)key def:(BOOL)def;
- (CGFloat)floatForKey:(NSString *)key def:(CGFloat)def;
- (NSInteger)intForKey:(NSString *)key def:(NSInteger)def;
@end

// 颜色工具: 支持 "#RRGGBB" 或 "颜色1/颜色2" (暗黑/其它模式)
UIColor *NDColorFromString(NSString *s, UIColor *fallback);
