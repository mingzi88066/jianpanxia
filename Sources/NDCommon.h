//
//  NDCommon.h
//  NiceDock
//

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>

#import "NDSettings.h"

// ---------------------------------------------------------------------------
// 调试日志：默认只在开启时输出，配合 Console / `log stream` 过滤 "[NiceDock]"
// 设置页里打开「调试日志」后才会打印，正式使用时可关掉避免刷屏。
// ---------------------------------------------------------------------------
#ifndef ND_LOG_ENABLED
#define ND_LOG_ENABLED 1
#endif

// 同时写 NSLog 与 /var/mobile/Library/Logs/NiceDock.log（实现见 NDLog.m）
#ifdef __cplusplus
extern "C" {
#endif
void NDLogWrite(NSString *msg);
void NDLogReset(void);
#ifdef __cplusplus
}
#endif

#if ND_LOG_ENABLED
#define NDLog(fmt, ...) NDLogWrite([NSString stringWithFormat:fmt, ##__VA_ARGS__])
#define NDLogIf(cond, fmt, ...) do { if (cond) NDLogWrite([NSString stringWithFormat:fmt, ##__VA_ARGS__]); } while (0)
#else
#define NDLog(fmt, ...) do {} while (0)
#define NDLogIf(cond, fmt, ...) do {} while (0)
#endif

// ---------------------------------------------------------------------------
// 动作 ID（与原版 tag 对齐：1001~1018 已从二进制中确认，1019 为全选）
// ---------------------------------------------------------------------------
typedef NS_ENUM(NSInteger, NDActionType) {
    NDActionNone          = 1000,
    NDActionUndo          = 1001,
    NDActionRedo          = 1002,
    NDActionBackspace     = 1003,
    NDActionCursorLeft    = 1004,
    NDActionCursorRight   = 1005,
    NDActionCopy          = 1006,
    NDActionPaste         = 1007,
    NDActionDelete        = 1008,
    NDActionCut           = 1009,
    NDActionGroup         = 1010,   // flagtag: 常用语分组
    NDActionInputMode     = 1011,
    NDActionDictate       = 1012,
    NDActionClear         = 1013,
    NDActionCloseKeyboard = 1014,
    NDActionNewline       = 1015,
    NDActionTranslate     = 1016,
    NDActionTextStart     = 1017,
    NDActionTextEnd       = 1018,
    NDActionSelectAll     = 1019,
};

typedef NS_ENUM(NSInteger, NDButtonType) {
    NDButtonTypeGroup    = 0,   // 文本分组
    NDButtonTypeShortcut = 1,   // 快捷操作
    NDButtonTypeApp      = 2,   // 打开应用
    NDButtonTypeNone     = 4,   // 不使用
};

typedef NS_ENUM(NSInteger, NDIconType) {
    NDIconTypeNone   = 0,
    NDIconTypeSymbol = 1,   // SF Symbol
    NDIconTypePNG    = 2,   // PNG (Library/NiceiOS/NiceLogX/icons)
};

NSArray *nd_default_dock_buttons(void);
NSArray *nd_normalize_buttons(NSArray *raw);
NSInteger nd_tag_for_name(NSString *name);
NSString *nd_name_for_tag(NSInteger tag);

UINotificationFeedbackGenerator *nd_haptic(void);
void nd_vibrate_if_needed(void);

@interface NSDictionary (ND)
- (id)nd_objectForKey:(id)k def:(id)def;
@end
