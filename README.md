# NiceDock —— NiceLogX「键盘 Dock 栏快捷键」的 roothide 复刻

对 `789.deb`（`com.niceios.nicelogx13-roothide` v1.0.2.1-8）做了完整逆向，
把其中 **键盘 Dock 栏多功能按钮** 这一套功能按原理 1:1 重写成了独立插件。
本仓库同时是逆向报告 + 可编译工程。

> 原包作者已多年未更新，本工程只保留「键盘 Dock 栏 / 常用语分组 / 剪贴板历史」
> 这组功能，去掉了激活验证、翻译服务器密钥、微信/QQ 菜单定制等与需求无关且
> 依赖作者私有服务的部分。

---

## 一、逆向结论（原版是怎么做的）

### 1. 包结构

```
Library/MobileSubstrate/DynamicLibraries/
    NiceLogX.dylib             2.0 MB   filter: Bundles = com.apple.UIKit, com.apple.springboard
    NiceLogXPasted.dylib       287 KB   filter: Executables = pasted
Library/PreferenceBundles/NiceLogXbundle.bundle   → 设置界面（PSListController 体系）
Library/PreferenceLoader/Preferences/NiceLogXbundle.plist
var/mobile/Library/NiceiOS/NiceLogX/
    dockthemes.plist           112 KB   6 套内置 Dock 主题（按钮数据模板）
    icons/*.png@3x                       按钮可用的 PNG 图标
```

关键点：dylib 的 **filter 是 UIKit 而不是具体 App**。UIKit 被几乎所有 App 加载，
所以插件天然“全 App 生效”——键盘就在当前 App 进程里。

两片 Mach-O（arm64 + arm64e），链接 `libsubstrate.dylib` 与 `libroothide.dylib`，
即 roothide 化后的 Cydia Substrate 方案（`MSHookMessageEx`）。

### 2. 混淆情况

作者用工具做过混淆，但**只混淆了符号名，没有打乱逻辑**：

* 类名/方法名被改写成 `UCS<数字><随机串>`（如 `UCS455knYUHikjbAKLEVIpsDFM`）；
  少数公开类保留原名：`CtrTableViewController`、`KeyBoardCollectionView`、
  `MenuCollectionView`、`DockCollectionViewCell`、`WordCollectionViewCell`、
  `KBDTransView`、`MSBIntegrateActionSheet` 等。
* `__data` 里插入大量 "跳到下一条指令" 的 PAC 空调用
  （`ldr x8,[data]; mov w9,#disc; braa x8,x9`，而该指针恰好指向下一条指令），
  纯干扰，不影响执行。
* 字符串（类名、动作名）基本明文，能从 `__cstring` 直接读出。

因此只要正确解码 `LC_DYLD_CHAINED_FIXUPS`（arm64e 的 chained pointer：next 在 bit51~61，
stride = 8 字节；bind 才有符号名），就能还原全部 ObjC 元数据。本仓库的
`work/` 目录下有当时用的解析脚本（`macholib.py` / `objc2.py` / `dis2.py` / `xref.py`）。

### 3. 全部 hook 点（19 处，`MSHookMessageEx`）

| 类 | 方法 | 作用 |
|---|---|---|
| `UIKeyboardDockView` | `initWithFrame:` | **核心**：%orig 之后把自己的 `KeyBoardCollectionView` 塞进 dock |
| `UIKeyboardDockView` | `setLeftDockItem:` / `setRightDockItem:` / `setCenterDockItem:` | 接管系统地球/听写按钮 |
| `UIKeyboardDockView` | `leftDockItem` / `rightDockItem` / `centerDockItem` | 同上（getter） |
| `UIKeyboardDockView` | `_dockItemButtonWasTapped:withEvent:` | 拦截系统 dock 按钮点击 |
| `UIKeyboardImpl` | `deleteBackward` | 文本变化时同步状态 |
| `UIKeyboardTouchInfo` | `setKey:` | 按键跟踪（振动/状态） |
| `UICalloutBar` | `setFrameForSize:` | 选择菜单（复制/粘贴条）位置修正 |
| `UIEditMenuInteraction` | `_editMenuPresentation:preparedMenuForDisplay:completion:` | iOS 16 选择菜单注入 |
| `_UIEditMenuPresentation` | `displayMenu:configuration:` | 同上 |
| `_UIContextMenuActionsListView` | `setDisplayedMenu:` | 同上 |
| `RBSDaemonProcessIdentity` | `_initDaemonWithJobLabel:pid:euid:` | 找到 `pasted` 守护进程 pid，做 IPC |
| `MMMenuController` | `notifyMenuWillShow` / `notifyMenuWillShow:` / `setMenuItems:` | 微信菜单 |
| `QQAIOMenuController` | `willShowMenu` / `setMenuItems:` | QQ 菜单 |
| `UICalloutBarButton` 等 | `applicationDidFinishLaunching:` / `__postPresentableWithSpecification:...` | SpringBoard 通知面板 |

> 与本需求直接相关的是 **`UIKeyboardDockView` 那 7 个 hook**，其余是翻译窗口、
> 微信/QQ 菜单、剪贴板守护进程通讯。

### 4. Dock 栏的注入原理

```
UIRemoteKeyboardWindow
  └─ rootViewController
      └─ bottomEdgeView                     ← 键盘底部那条“安全区”容器
          └─ UIKeyboardDockView             ← 系统用来放 地球/听写 按钮的 view
              ├─ (系统) UIKeyboardDockItem  ← 地球
              ├─ (系统) UIKeyboardDockItem  ← 听写
              └─ (注入) KeyBoardCollectionView  ← 原版塞进来的自定义按钮网格
```

原版在 `-initWithFrame:` 里做了三步：

1. `%orig` 得到系统 dock view；
2. `[[KeyBoardCollectionView alloc] initWithViewController: dockView]`，
   然后 `[dockView setCtrlview: collectionView]`、`[dockView addSubview:...]`；
3. 读设置里的 `commtextenable` 决定是否启用，`hideearthmic` 决定是否隐藏系统图标。

定位 dock view 的代码（`-getkeyboarddockview`）反编译后等价于：

```objc
Class winCls = NSClassFromString(@"UIRemoteKeyboardWindow");
UIWindow *win = [winCls remoteKeyboardWindowForScreen:[UIScreen mainScreen] create:NO];
UIView *edge = [win.rootViewController performSelector:@selector(bottomEdgeView)];
for (UIView *v in edge.subviews)
    if ([NSStringFromClass(v.class) isEqualToString:@"UIKeyboardDockView"]) return v;
```

这就是为什么设置里写「**仅支持 iPhoneX 系列设备**」——只有带 Home Indicator 的机型，
键盘底部才有这条可用的 dock 带；也解释了footer「不能使用键盘位置下移的插件」，
因为那条带子的高度被别的插件改过之后，按钮会溢出。

布局：`KeyBoardCollectionView` 用 `UICollectionView` + 自己算的 section inset
（把每行按钮宽度求和，`inset = (宽 - 总宽)/2` 实现居中），
`groupoffsety / groupoffsetx` 是整体位移，所以按钮能压在上/下任意位置。

### 5. 动作系统（还原自 switch 跳转表）

`KeyBoardCollectionView -shortcutAction:Sender:Mtype:` 用的是 `mtype` 的
**跳转表**（`0x34cd8`，18 个 int32 偏移），逐项还原后：

| tag | 动作 | 实现 |
|---|---|---|
| 1001 | 撤销 | `[input.undoManager undo]` |
| 1002 | 重做 | `[input.undoManager redo]` |
| 1003 | 退格 | `[UIKeyboardImpl.activeInstance deleteFromInput]` |
| 1004 | 光标左移 | `selectedTextRange` + `positionFromPosition:offset:-1` |
| 1005 | 光标右移 | 同上 `offset:+1` |
| 1006 | 复制 | **空选区先 `selectAll:` 再 `copy:`** |
| 1007 | 粘贴 | `[input paste:nil]` + `setCurStart:` |
| 1008 | 删除 | 算 range → `setSelectedTextRange:` → `deleteBackward` |
| 1009 | 剪切 | 空选区先 `selectAll:` 再 `cut:` |
| 1010 | 标记/分组 | `isSelected` 判断后弹分组列表 |
| 1011 | 输入法 | `handleInputModeListFromView:withEvent:` |
| 1012 | 听写 | `startDictation / stopDictation` |
| 1013 | 清空 | `[UIKeyboardImpl.activeInstance handleClear]` |
| 1014 | 关闭键盘 | `[UIKeyboardImpl.activeInstance hideKeyboard]` |
| 1015 | 换行 | `insertText:@"\n"` |
| 1016 | 翻译 | 取选中/全文 → 请求翻译接口 → 回填 |
| 1017 | 文本开始 | `beginningOfDocument` |
| 1018 | 文本结尾 | `endOfDocument` |

注意 `input` 就是 `[UIKeyboardImpl activeInstance]`——它本身实现了 `UITextInput`，
会把 `insertText:` / `copy:` / `selectedTextRange` 转发给真正的输入框 responder。
这是整套动作能对所有 App 通用的关键。

### 6. 按钮数据模型（`dockthemes.plist` 逆向出的字段）

一个 dock 按钮就是一个字典，字段与原版设置界面完全对应：

```text
btntype        0=文本分组  1=快捷操作  2=打开应用  4=不使用
title          标题（可空）
icontype       0=不使用 1=符号图标(SF Symbol) 2=PNG图标
icontext       SF Symbol 名字，或 PNG 文件名
hotkeytype     { name:动作名, tag:动作ID, img:图标, visible:1 }
list           分组内的常用语条目 [{title,text,tag}]
width/height/cradius/fontsize/sbiconsize     单按钮覆盖样式
bgcolor/bdcolor/textcolor                     "#RRGGBB" 或 "颜色1/颜色2"（暗黑/其它）
transparency   背景透明度 0~1
boldfont       标题粗体
iconcolortp    0=保持原色 1=黑白自适应 2=自定义
iconcolorvalue 自定义图标颜色
hideappicon    不显示应用图标
```

`"颜色1/颜色2"` 的双色语义（暗黑/非暗黑）在本复刻里由 `NDColorFromString` 实现。

### 7. 设置存储

原版用 `NSUserDefaults` 域 **`com.niceios.nicelogx13`**，键名（可直接沿用）：
`commtextenable`、`commbuttons`、`shortcutbuttons`、`hideearthmic`、`hidekeyboard`、
`popwhenselect`、`groupoffsety`、`groupoffsetx`、`historycounts`、`textgroupitemcount`、
`watchpsb`、`continuitypb`、`exceptcopyapps`、`kbdvibration`、`kbdvibrationmode`、
`tbs_*`（按钮样式）、`transserver`/`transmode`/`nativelanguage`/`reverselanguage`（翻译）。

### 8. 剪贴板历史

`NiceLogXPasted.dylib` 注入系统守护进程 `pasted`，在那里拦截写入并落盘；
App 侧通过 XPC / `CPDistributedMessagingCenter`（`rocketbootstrap`）读取，
所以历史能跨 App 共享，并带「来源 App」图标。这就是工程里最难无依赖复刻的一环
（沙盒 App 不能直接读 `/var/mobile/Library/Preferences`）。

---

## 二、本复刻工程

```
NiceDock/
├─ Makefile                  # tweak，THEOS_PACKAGE_SCHEME = roothide
├─ control
├─ Tweak.xm                  # 全部 hook（UIKeyboardDockView / UIPasteboard / 通知）
├─ Sources/
│  ├─ NDCommon.h             # 动作枚举 / 类型枚举
│  ├─ NDSettings.h/.m        # 设置读取（沿用 com.niceios.nicelogx13）+ 颜色解析 + 默认按钮
│  ├─ NDStore.h/.m           # 常用语分组 + 剪贴板历史持久化
│  ├─ NDActions.h/.m         # 19 个动作，与原版 tag 一一对应
│  └─ NDDockBar.h/.m         # Dock 栏视图 + 按钮 + 常用语/历史面板 + 注入管理
├─ prefs/
│  ├─ Makefile
│  ├─ Info.plist             # bundle 标识（com.nicedock.nicedock.prefs）
│  ├─ icon.png/@2x/@3x       # 设置列表图标（蓝紫渐变 + 键盘）
│  └─ NDPrefs.m              # 设置界面（PSListController 体系）
├─ layout/Library/...        # filter plist + PreferenceLoader 入口
└─ .github/workflows/build.yml  # 云端出 deb（roothide theos + GitHub Actions）
```

### 落地方式（与你原来的用法一致）

1. 沿用原版设置域 `com.niceios.nicelogx13`，所以**已有的 `commbuttons` 配置和
   `dockthemes.plist` 可以直接导入**；
2. 默认 10 个按钮就按截图排：`全选 / 复制 / 粘贴 / 撤销 / 听写`、
   `编程 / 历史 / 左移 / 右移 / 关闭`；
3. 按钮点击 → `NDActions` 分发（同 tag 表）；分组按钮 → 弹出面板（历史为 2 列、
   带 App 图标与时间，列数取 `textgroupitemcount`）。

### 构建（需要 macOS + Theos）

```bash
export THEOS=~/theos                     # 建议用 roothide 的 theos 分叉
cd NiceDock
make package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=roothide
# 产出 packages/com.nicedock.nicedock_1.0.0_iphoneos-arm64.deb
make install                             # 需已配置 THEOS_DEVICE_IP
```

roothide 的关键就是 `Makefile` 里的：

```make
export THEOS_PACKAGE_SCHEME = roothide
```

它的作用是把包做成 **roothide 能认的形态**：`Architecture: iphoneos-arm64`、
安装路径仍写标准的 `/Library/MobileSubstrate/DynamicLibraries/...`，
真正的「隐根」由 roothide 自己的包管理器在 jbroot 里落地。
所以**不要**自己往路径里塞 `/var/jb` 或 `/var/mobile/Library/roothide` 前缀，
也别在代码里硬编码 jbroot 路径——本工程所有运行期读写都走
`NSHomeDirectory()` / `NSTemporaryDirectory()` / 标准 Preferences 域。

### 云端出包（Windows 也能用）

工程里带了 `.github/workflows/build.yml`：

1. 把 `NiceDock/` 推到一个 GitHub 仓库（`.github/` 要在仓库根目录）；
2. 仓库 → Actions → **Build NiceDock (roothide)** → Run workflow；
3. 跑完后在 Artifacts 里下载 `NiceDock-roothide-deb`。

流程是：macOS runner → clone `roothide/theos` → 下载 iOS SDK →
`make package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=roothide` → 上传 deb。
第一次跑如果 SDK 版本对不上，改 workflow 里 `TARGET` 或换一个 SDK 目录即可。

### 安装 / 卸载

```bash
# 设备上（roothide 环境下，Sileo / Filza / SSH 都行）
dpkg -i com.nicedock.nicedock_1.0.0_iphoneos-arm64.deb
killall -9 SpringBoard      # 或者直接注销/重启
```

卸载：`dpkg -r com.nicedock.nicedock`（设置项会留在 `com.niceios.nicelogx13` 里，
想彻底清掉就 `rm /var/mobile/Library/Preferences/com.niceios.nicelogx13.plist`）。

> 依赖：`mobilesubstrate`（roothide 化）与 `preferenceloader`。Sileo 会自动装。

---

## 三、与原版的差异 / 已知限制

| 项目 | 原版 | 本复刻 |
|---|---|---|
| 注入锚点 | `UIKeyboardDockView -initWithFrame:` | 相同 |
| 动作集 | 18 + 隐藏项 | 19（含「全选」独立项） |
| 常用语分组 | `commbuttons` + 独立编辑界面 | `commgroups`（避免与 dock 按钮数据冲突），界面可增删改 |
| 剪贴板历史 | `pasted` 守护进程 + XPC，跨 App | 进程内捕获 + 共享 plist 兜底；**跨 App 共享需要 daemon**，见下 |
| 翻译 | 百度/谷歌（作者私有 key） | 可换的 Google 免费端点，无 key |
| 激活验证 | nicehelper XPC 授权 | 已移除 |
| 微信/QQ 菜单 | 有 | 未做（与本需求无关） |
| 隐藏地球/听写 | hook dock item getter/setter | hook setter + 遍历隐藏子视图 |

### 需要在真机上确认的两点

1. **Dock 条高度**：不同系统版本 `UIKeyboardDockView` 的高度不一样（iPhone X 机型约等于
   底部安全区 + 一行，≈45pt）。两排按钮（默认 2×5）需要 ≈86pt，所以按
   `y = db.height - barH + groupoffsety` 让它往上溢出到键盘最后一行上方，
   同时把 dock 及其上两级容器的 `clipsToBounds` 关掉，避免被裁。
   如果仍被裁或压住键盘内容，改 `NDDockBar.m` 里 `relayout` 的 `y`（只有一行），
   或在设置里调「分组列表上下位移」。
2. **剪贴板跨 App**：如果只在 App 内记录，历史是「各 App 各自一份」。要像原版一样
   全局共享，需要把 `NDStore` 的历史读写搬到一个守护进程里（原版是 `pasted`），
   再通过 mach/CPDistributedMessagingCenter 暴露给 App。工程里
   `NDStore -candidatePaths` 已经预留了 `/var/mobile/Library/Preferences/NiceiOS/`
   路径，SpringBoard 注入的那份能写进去，普通 App 只读得到自己能读的那份。

   还有一条更省事的路（没写进来，因为要依赖 roothide 的私有 API，怕编不过）：
   roothide 提供 `jbroot()`，把历史文件放到 **jbroot 内**的路径上，注入到 App 的
   tweak 通常能读到 jbroot —— 这样就免掉守护进程。做法是把
   `NDStore -candidatePaths` 的第一项改成
   `[NSString stringWithFormat:@"%s/var/mobile/Library/NiceiOS/NiceLogX_history.plist", jbroot("")]`，
   并用 `__attribute__((weak_import))` 弱链接 `jbroot`，取不到就退回现在这套。

---

## 四、交付前自检（这次补的一轮修 bug）

没有 Mac 没法真编译，所以把「编译期会直接挂」的地方逐一挑出来改了：

| 问题 | 位置 | 处理 |
|---|---|---|
| `NDDockBar` 头文件写成 `UIView`，`.m` 里却用了 `contentSize` / `showsVerticalScrollIndicator`（UIScrollView API） | `NDDockBar.h` | 改成 `: UIScrollView`，并 `scrollEnabled = NO`（只当容器，不抢触摸） |
| `intForKey:def:` 在 `.m` 里实现、头文件没声明，`NDActions.m` 调用报 “no visible @interface” | `NDSettings.h` | 补上 `boolForKey:def:` / `floatForKey:def:` / `intForKey:def:` 声明 |
| 设置页 `linkCell:` 里用 `[NDDockButtonsController class]`，但该 `@interface` 在后面才出现 | `prefs/NDPrefs.m` | 顶部统一前向声明所有控制器；删掉后面重复的 `@interface`（重复声明会直接报错） |
| `spec->action = @selector(...)` 依赖 `PSSpecifier` 的 `action` ivar，不同版本头文件里可能是 `_action` 或不可见 | `prefs/NDPrefs.m` | 改为 `NDSetSpecifierAction()`，走 `class_getInstanceVariable("action"/"_action")` |
| `(unsigned long)[NDPref(@"commbuttons", ...) count]`：`NDPref` 返回 `id`，ARC 下 `id → 整数` 需要桥接转换 | `prefs/NDPrefs.m` | 先取成 `NSArray *` 再 `.count` |
| 各控制器 `-specifiers` 没写回 `_specifiers`，`reloadSpecifiers` 可能拿到旧的 | `prefs/NDPrefs.m` | 统一 `_specifiers = s; return _specifiers;` |
| 测试文本框想用自定义 cell，`cellClass` 传了字符串 | `prefs/NDPrefs.m` | 改为 `NSClassFromString(@"NDTestCell")`（传 Class 对象） |
| 分组面板第二次点击会叠出两个面板 | `NDDockBar.m` | 先 `[_panel dismiss]` 再新建，并在弹面板前 `reloadGroups` 拿最新分组 |
| 设置里改了分组，键盘里不刷新（分组有缓存） | `NDStore.h/.m` | 新增 `-reloadGroups`，Darwin 通知里调用 |
| `-initWithFrame:` 时机太早时按钮栏不出现 | `NDDockBar.m` / `Tweak.xm` | 新增 `-attachIfNeeded` + `-findDockView`（走 `UIRemoteKeyboardWindow → bottomEdgeView` 链路），并监听 `UIKeyboardDidShowNotification` 兜底 |
| 设置页没有图标 | `prefs/icon.png` 等 | 生成 29/58/87 三档图标，`bundle.mk` 里用 `_RESOURCE_FILES` 打进 bundle；补 `prefs/Info.plist` |

全部源码再做了一遍词法级括号/`@interface`-`@end` 配对检查（`{}` `()` `[]` 均为 0），
剩下只有真机才能验证的部分（dock 高度、跨 App 剪贴板）。

---

## 五、真机验证清单

1. 装 deb → 重启 SpringBoard（或注销）；
2. 设置里出现 **NiceDock** 条目，图标是蓝紫渐变键盘；
3. 进任意 App 点输入框弹键盘 → 键盘底出现两排按钮
   （全选/复制/粘贴/撤销/听写 · 编程/历史/左移/右移/关闭）；
4. 点「全选」「复制」「粘贴」「撤销」看输入框反应；
5. 点「历史」弹面板：应显示 App 图标 + `HH:mm` / `昨天 HH:mm` / `MM-dd HH:mm`；
   点条目回填文本；
6. 设置里开「隐藏地球和听写图标」→ 系统那两颗图标消失，自定义按钮仍可点；
7. 调「分组列表上下位移」→ 按钮组整体上下移动；
8. 设置里改按钮标题/图标/颜色 → 键盘里立即生效（Darwin 通知刷新）。

出问题时先看日志：

```bash
# 确认 tweak 被 UIKit 加载了
grep -i nicedock /var/log/syslog | tail
# 确认 dylib 与设置 bundle 确实装上了（路径在 roothide 的 jbroot 里，
# 从 Sileo 的“已安装”页面看文件位置最省事）
find / -name "NiceDock.dylib" 2>/dev/null
```
