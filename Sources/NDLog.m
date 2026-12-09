//
//  NDLog.m
//  NiceDock
//
//  NSLog 之外再把日志落到文件里，方便在没有 Console / syslog 的环境
//  （例如只用 MCP 连着的越狱设备）直接 cat 出来看。
//

#import <Foundation/Foundation.h>
#import <stdio.h>
#import <time.h>

#define ND_LOG_PATH "/var/mobile/Library/Logs/NiceDock.log"

void NDLogWrite(NSString *msg)
{
    if (!msg) return;

    // 1) 控制台
    NSLog(@"[NiceDock] %@", msg);

    // 2) 文件（追加写，open/close 保证多进程/多线程下不互相踩）
    time_t t = time(NULL);
    struct tm tmv;
    localtime_r(&t, &tmv);
    char ts[32];
    strftime(ts, sizeof(ts), "%H:%M:%S", &tmv);

    FILE *fp = fopen(ND_LOG_PATH, "a");
    if (!fp) {
        // 目录可能不存在，建一次再试
        [[NSFileManager defaultManager] createDirectoryAtPath:@"/var/mobile/Library/Logs"
                                 withIntermediateDirectories:YES
                                                  attributes:nil
                                                       error:NULL];
        fp = fopen(ND_LOG_PATH, "a");
    }
    if (fp) {
        fprintf(fp, "%s %s\n", ts, msg.UTF8String);
        fclose(fp);
    }
}

void NDLogReset(void)
{
    remove(ND_LOG_PATH);
}
