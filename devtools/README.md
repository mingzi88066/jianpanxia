# devtools

真机联调用的辅助脚本（Windows 侧，配合 iPhone 上的 iOS MCP 服务）。

- `usbmux.py`  —— 通过 USB 走 usbmuxd 端口映射（不需要越狱、不需要 IP 同网段）
- `mcp.py`     —— 极简 MCP 客户端（Streamable HTTP + usbmux），支持 `tools` / `call`
- `dev.py`     —— 真机命令/文件推送封装
- `pngtool.py` —— 纯 Python PNG 裁剪放大（无 Pillow 环境用）

设备上的诊断探针（思路记录，按需重建）：

```c
/* ndtest.c —— 直接 dlopen 并打印 dlerror() */
#include <dlfcn.h>
#include <stdio.h>
int main(int c, char **v){ void *h = dlopen(v[1], RTLD_NOW); printf("%s\n", h?"OK":dlerror()); return 0; }
```

编译与签名（设备上）：

```bash
SDK=/var/mobile/theos/sdks/iPhoneOS16.5.sdk
clang -target arm64e-apple-ios16.0 -isysroot $SDK -Wl,-undefined,dynamic_lookup -o ndtest ndtest.c
ldid -S/var/mobile/ent.plist ndtest   # 需要 platform-application 才能执行
```
