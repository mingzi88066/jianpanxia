//
//  NDActions.h
//  NiceDock
//

#import <UIKit/UIKit.h>
#import "NDCommon.h"

@interface NDActions : NSObject

// 执行一个 dock 按钮的动作
+ (void)perform:(NSDictionary *)button hostView:(UIView *)host;

// 直接执行某个动作 ID
+ (BOOL)performAction:(NDActionType)type hostView:(UIView *)host;

// 当前文本输入对象（UIKeyboardImpl 实现了 UITextInput，会转发给真实 responder）
+ (id<UITextInput>)currentTextInput;

// 向当前输入框插入文本
+ (void)insertText:(NSString *)text;

@end
