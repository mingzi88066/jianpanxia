//
//  NDDockBar.h
//  NiceDock
//

#import <UIKit/UIKit.h>

@interface NDDockBar : UIScrollView

@property (nonatomic, weak) UIView *dockView;      // UIKeyboardDockView
@property (nonatomic, copy) void (^onNeedsRelayout)(void);

- (instancetype)initWithDockView:(UIView *)dock;
- (void)reloadData;
- (CGFloat)desiredHeight;

@end

@interface NDDockManager : NSObject
+ (instancetype)shared;
- (void)attachToDockView:(UIView *)dock;
// 兜底：某些系统版本上 -initWithFrame: 的时机太早，等键盘弹出来再找一遍 dock
- (void)attachIfNeeded;
- (UIView *)findDockView;
- (BOOL)isAttached;
- (void)detach;
- (void)relayout;
- (void)hideSystemDockItems:(UIView *)dock;
@end
