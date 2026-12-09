//
//  NDStore.h
//  NiceDock
//
//  常用语分组 + 剪贴板历史 的持久化层
//

#import <Foundation/Foundation.h>

@interface NDPhrase : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *text;
@property (nonatomic, assign) NSInteger tag;
+ (instancetype)fromDict:(NSDictionary *)d;
- (NSDictionary *)toDict;
@end

@interface NDGroup : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, assign) NSInteger tag;
@property (nonatomic, assign) BOOL visible;
@property (nonatomic, strong) NSMutableArray<NDPhrase *> *items;
+ (instancetype)fromDict:(NSDictionary *)d;
- (NSDictionary *)toDict;
@end

@interface NDHistoryItem : NSObject
@property (nonatomic, copy) NSString *text;
@property (nonatomic, copy) NSString *app;
@property (nonatomic, assign) NSTimeInterval date;
@end

@interface NDStore : NSObject

+ (instancetype)shared;

#pragma mark 分组
- (NSArray<NDGroup *> *)groups;
- (NDGroup *)groupWithTag:(NSInteger)tag;
- (NDGroup *)groupWithName:(NSString *)name;
- (void)saveGroups:(NSArray<NDGroup *> *)groups;
- (void)reloadGroups;      // 设置被别的进程改过之后，丢掉缓存重新读

#pragma mark 剪贴板历史
- (NSArray<NDHistoryItem *> *)history;
- (void)addHistoryText:(NSString *)text app:(NSString *)app;
- (void)removeHistoryAt:(NSInteger)idx;
- (void)clearHistory;

@end

extern NSString *NDHistoryDidChangeNotification;
