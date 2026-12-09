# 键盘侠（NiceDock）开发进度

> 一款 roothide（隐根）越狱插件：接管 iOS 键盘底部的 Dock 条，变成可自定义的多功能快捷键栏。
> 复刻对象：`com.niceios.nicelogx13-roothide` v1.0.2.1-8（NiceLogX【Roothide】）的「键盘 Dock 栏多功能按钮」功能。

## 一、已完成

### 1. 逆向（已完成）

从 `789.deb` 中解包出 arm64e 主二进制，自研 Mach-O 解析（含 `LC_DYLD_CHAINED_FIXUPS` 解析）、
ObjC 元数据还原、交叉引用分析，得到：

- **19 处 `MSHookMessageEx`**，核心注入点是 `UIKeyboardDockView -initWithFrame:`：
  `%orig` 之后把自定义 UICollectionView 塞进 Dock 条，并隐藏系统自带的「地球 / 听写」按钮；
  通过 `UIRemoteKeyboardWindow → rootViewController.bottomEdgeView → subviews(UIKeyboardDockView)`
  反向定位 Dock 视图（原版私有方法 `-getkeyboarddockview`）。
- **动作 tag 表**（`shortcutAction:Sender:Mtype:` 跳转表 @0x34cd8）：
  `1001 undo / 1002 redo / 1003 backspace / 1004 左移 / 1005 右移 / 1006 copy（空选区先全选）/
  1007 paste / 1008 delete / 1009 cut / 1010 标记·分组 / 1011 输入法 / 1012 听写 /
  1013 clear / 1014 hideKeyboard / 1015 换行 / 1016 翻译 / 1017 文本开始 / 1018 文本结尾`，
  复刻里补了 `1019 全选`。
- **动作输入源**：`[UIKeyboardImpl activeInstance]` 实现 `UITextInput`，把动作转发给真实 responder。
- **设置域**：沿用 `com.niceios.nicelogx13`，走 `CFPreferences` + Darwin 通知 `com.nicedock.prefschanged`。
- 混淆特征：类/方法名 `UCS<数字><随机串>`，`ldr+mov w9,#disc+braa` 的空调用噪声；字符串明文可读。

### 2. 复刻工程（已完成，可编译）

```
NiceDock/
├─ Makefile                # tweak（THEOS_PACKAGE_SCHEME = roothide）
├─ control                 # com.nicedock.nicedock, iphoneos-arm64
├─ Tweak.xm                # hook：UIKeyboardDockView / UIPasteboard / 通知 + 自检诊断
├─ Sources/
│  ├─ NDCommon.h           # 动作/按钮/图标枚举 + NDLog 调试宏
│  ├─ NDSettings.h/.m      # 设置读取、颜色解析、默认 10 按钮
│  ├─ NDStore.h/.m         # 常用语分组 + 剪贴板历史持久化
│  ├─ NDActions.h/.m       # 19 个动作实现（与原版 tag 对齐）
│  └─ NDDockBar.h/.m       # Dock 栏视图、按钮、常用语/历史面板、注入管理器
├─ prefs/                  # 设置界面（PSListController 体系）+ Info.plist + 图标
├─ layout/                 # filter plist、PreferenceLoader 入口、DEBIAN/postinst
└─ .github/workflows/build.yml   # 云端出包（macOS + Theos）
```

功能覆盖：两排可自定义按钮（全选/复制/粘贴/撤销/听写、编程/历史/左移/右移/关闭）、
常用语分组面板、剪贴板历史面板（App 图标 + 时间，2 列布局）、
分组上下/左右位移、按钮尺寸/圆角/字号/颜色/透明度/图标（SF Symbol 或 PNG）、
震动、面板弹出时机、剪贴板白/黑名单。

## 二、真机联调（iPhone 16,2 / iOS 17.0.2 / roothide，全自动通过 MCP 完成）

设备上已装完整 Theos + clang 16 + ldid + dpkg，可直接在手机里编译打包。

已经跑通的链路：
USB（usbmux）→ MCP 8090 → 推源码到 `/var/mobile/NiceDock` → `make package` → dpkg 安装 →
崩溃日志/syslog 读取 → 截图/点击/OCR → 全自动验证。

### 定位到的 4 个真问题

| # | 现象 | 根因 | 状态 |
|---|---|---|---|
| 1 | tweak 完全没被注入（syslog 无任何日志） | dylib 依赖 `/Library/Frameworks/CydiaSubstrate.framework/CydiaSubstrate`，本机是 ellekit/libhooker，dyld 直接拒绝加载 | **待修**：改为 `-Wl,-undefined,dynamic_lookup` 不硬依赖 substrate |
| 2 | 打开设置 →「键盘侠」立刻崩溃（EXC_BAD_ACCESS/SIGBUS in `readClass`） | 设备上 `clang 16 + ld-classic 951.9` 生成的 **arm64e ObjC 镜像**在这台 iOS 17.0.2 上必崩；纯 C 镜像正常，未签名也一样崩 → 与 ldid 无关，是链接器产物问题 | **待解**：换工具链编译（CI 或本机交叉编译），签名仍可在设备上 ldid 完成 |
| 3 | `NSPasteboard`/tweak 无日志 | 因 #1 未加载，不是日志通道问题 | 随 #1 |
| 4 | Sileo 弹出 dpkg 相关提示 | 我们绕过 Sileo 直接用原始 `dpkg -i` 安装，Sileo 检测到 dpkg 锁被外部占用；包状态实际是 `ii`（正常） | 正常，知会即可 |

另：`control` 的 Architecture 必须是 `iphoneos-arm64e`（本机 dpkg 架构），
且 `control` 必须是 LF 换行，否则 `dpkg-deb` 解析失败。

### 验证方法论（可复用）

在设备上编译了三个探针程序（`devtools/` 有对应思路），用来把「加载失败」变成可读结论：

- `ndtest <path>`：`dlopen` 指定 dylib 并打印 `dlerror()`。
- `ndprobe <path>`：先预加载 `Preferences / PreferencesUI / SettingsFoundation`，再 `dlopen` 目标（模拟设置进程环境）。
- `ndtest3`：枚举 `PSTableCell / PSGroupCell / PSStaticCell...` 是否真实存在、父类、所属镜像。

结论：`PSGroupCell / PSSwitchCell / PSEditTextCell / PSLinkListCell` 在 Preferences 本体里**不存在**
（iOS 17 已迁移），因此 `PSCellType` 直接用字符串常量更安全，不能 `NSClassFromString` 依赖父类。

## 三、下一步

1. **换工具链编译**（当前唯一硬阻塞）
   - 方案 A：GitHub Actions（`macOS + Theos + roothide`）出包 —— 仓库已带 workflow，最省事、最可靠。
   - 方案 B：本机 Windows 交叉编译（clang + ld64.lld + theos SDK），签名仍在设备上 `ldid -S` 完成。
2. 去掉 substrate 硬依赖后，验证 tweak 是否被注入（看 syslog `[NiceDock]`）。
3. 真机上按实际机型调 Dock 条高度/偏移（`NDDockBar.m -relayout` 的 `y`，或设置里的「分组列表上下位移」）。
4. 跨 App 剪贴板历史：原版靠 `pasted` 守护进程 + rocketbootstrap XPC；复刻先做进程内捕获，后续再补 daemon 或 jbroot 共享路径。

## 四、构建

```bash
# 需要 macOS + Theos（或 GitHub Actions）
export THEOS=~/theos
cd NiceDock
make package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=roothide
# → packages/com.nicedock.nicedock_1.0.0_iphoneos-arm64.deb
```

安装：`dpkg -i <deb>`（或 Sileo/Filza），随后 `killall -9 SpringBoard`。

---

## 五、真机现场诊断（2026-12-09 21:20~21:55，MCP 直连 iPhone16,2 / iOS 17.0.2 / roothide）

### 现象
1. **设置页闪退**：`Preferences-*.ips` 是 `EXC_BAD_ACCESS / SIGBUS`，栈为
   `readClass(objc_class*) ← map_images_nolock ← dlopen(NiceDockPrefs.bundle)`。
   崩溃发生在 dyld 加载我们编的 ObjC 镜像、objc 处理类列表时，业务代码还没执行。
2. **tweak 完全不注入**：用自写探针 `ndtest <dylib>` 直接 dlopen 装好的 `NiceDock.dylib`，
   同样 SIGBUS 在同一处 —— 不是 libhooker 不注入，而是镜像一加载就崩。

### 对照实验（均在手机本地执行）
- 原版 `NiceLogX.dylib`（Xcode 编的）dlopen **5/5 成功**；
- 纯 C bundle、带虚表的 C++ bundle：**成功**；
- 最小 ObjC bundle（一个空类，clang16 编）：**5/5 SIGBUS**；
- 加分类 / 加协议 / 非 ARC / `-O0` / `-fptrauth-abi-version=0` /
  `-fobjc-runtime=ios-13.0|11.0` / `-Wl,-no_fixup_chains` / minos 14.0 /
  arm64 切片 / 清零 `__objc_imageinfo` flags / 手工重新链接：**全部无效**。

### 根因
设备自带 **clang 16（Procursus）+ ld64 951.9** 产出的 ObjC 镜像里，`class_ro_t` 的
`name` 字段是 **32 位相对偏移**（实测值 `0x00007ff9`，正好等于 `__objc_classname`
节的 vmaddr），而 iOS 17.0.2 的 libobjc 仍按**绝对指针**解释 → 解引用 `0x7ff9`
→ SIGBUS。C/C++ 镜像没有这套元数据，所以正常；原版是 Xcode 的 clang/ld 编的，布局正确。

**结论：手机上这套工具链编不出 iOS 17.0.2 能加载的 ObjC 镜像，出包必须走 macOS + Xcode。**

### 本轮顺带修好的（已进仓库）
- `Makefile` / `prefs/Makefile`：`ARCHS=arm64e`（arm64 切片会被 arm64e 进程拒绝）；
  去掉本机不存在的 `THEOS_PACKAGE_SCHEME=roothide`。
- substrate 依赖路径：把 Theos 的 `vendor/lib/CydiaSubstrate.framework/CydiaSubstrate.tbd`
  与 `vendor/lib/iphone/rootless/...` 的 `install-name` 改成 `/usr/lib/libsubstrate.dylib`
  （roothide 上该路径软链到 `libhooker.dylib`）。原来指向
  `/Library/Frameworks/CydiaSubstrate.framework/CydiaSubstrate`，dyld 找不到会**跳过整个 dylib**。
- 新增 `Sources/NDLog.m`：日志同时写 `NSLog` 与 `/var/mobile/Library/Logs/NiceDock.log`，
  无 Console 也能读；`NDLogWrite` 用 `extern "C"`（`.xm` 按 ObjC++ 编译）。
- `%ctor` 启动打点（pid / 进程名 / 是否存在 `UIKeyboardDockView`），确认注入用。
- `control` 的 `Architecture: iphoneos-arm64e`（否则 dpkg 拒装）。

### 下一步
1. 出包改到 **macOS + Xcode clang/ld**（或 GitHub Actions 的 macOS runner），设备只负责安装联调。
2. Mac 侧命令：
   ```bash
   export THEOS=~/theos
   cd NiceDock
   make package FINALPACKAGE=1 ARCHS=arm64e TARGET=iphone:clang:latest:15.0
   ```
3. 装完 `killall -9 SpringBoard`，看 `/var/mobile/Library/Logs/NiceDock.log` 里是否出现
   `===== NiceDock 1.0.0 已注入 =====`。
