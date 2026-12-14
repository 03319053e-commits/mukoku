# Mukoku 無刻

给无刻键帽 HHKB（英文配列）用的 Mac 快捷键速查表：Liquid Glass 设计，内置改键，可以导入 Karabiner 规则。

A Liquid Glass shortcut cheat sheet for the HHKB (US layout, blank keycaps) on macOS. Hold ◇ and every shortcut of the frontmost app shows up on the keycaps. Also does key remapping and imports Karabiner-Elements rules.

**下载 / Download:** [Mukoku-1.0.0-arm64.zip](https://github.com/03319053e-commits/mukoku/releases/latest) · Apple Silicon · macOS 26+

按住 ◇（⌘）片刻，屏幕中间浮出一块 Liquid Glass 面板：上面是一把 1:1 比例的 HHKB（英文配列、无刻键帽），当前应用的每个快捷键都直接写在对应的空白键帽上，下面是按菜单分组的完整列表。HHKB 上不存在的键（方向键、F 键、Home/End、Del…）会写在键帽**前沿**，表示要按住 Fn，比如 ⌘← 写在 `;` 的前沿 = ◇ + Fn + ;。

它同时是一个轻量改键工具：照着背面的 DIP 开关设置键位，可以逐键修改，也可以导入 Karabiner-Elements 的规则，用系统自带的 hidutil 和事件监听来执行。

## 安装

1. 从 [Releases](https://github.com/03319053e-commits/mukoku/releases/latest) 下载 `Mukoku-1.0.0-arm64.zip`，解压后把 `Mukoku.app` 拖进「应用程序」。
2. 发布版只做了 ad-hoc 签名（没有 Apple 开发者证书，也没有公证），第一次打开时 macOS 会拦下来，提示无法验证。到「系统设置 › 隐私与安全性」，在“安全性”一栏点 **仍要打开**，再确认一次即可。也可以在终端里去掉隔离标记：
   ```bash
   xattr -dr com.apple.quarantine /Applications/Mukoku.app
   ```
3. 按下面「第一次打开」授予辅助功能权限。

每个版本的 ad-hoc 签名都不一样。升级后要在「辅助功能」列表里删掉旧的 Mukoku，再重新授权。

## 环境

- macOS 26 Tahoe 或更新（Liquid Glass 需要）
- Apple Silicon Mac（发布版只含 arm64）
- 自己编译需要 Xcode 26 或更新

## 编译

**方法 A：Xcode**

1. 打开 `Mukoku.xcodeproj`，选 Mukoku scheme，⌘R 运行。
2. 默认用 “Sign to Run Locally” 签名，不需要开发者账号。建议在 *Signing & Capabilities* 里换成你自己的 Team。不然每次重新编译后签名都会变，macOS 会让你重新授予辅助功能权限。

**方法 B：命令行**

```bash
./build.sh            # 生成 build/Mukoku.app
./build.sh install    # 同时复制到 /Applications
```

**方法 C：打包发布版**

```bash
scripts/release.sh    # 生成 dist/Mukoku-<版本>-arm64.zip
```

用 Release 配置编译 arm64，做 ad-hoc 签名（不带调试用的 get-task-allow 权限），校验签名和架构，然后打成 zip 并输出 SHA-256。版本号取自工程里的 `MARKETING_VERSION`。

## 第一次打开

1. Mukoku 是菜单栏应用（右上角的键盘图标），没有 Dock 图标。
2. 系统会请求**辅助功能**权限：在「系统设置 › 隐私与安全性 › 辅助功能」里打开 Mukoku。读菜单快捷键、监听 ◇、执行组合映射都需要它。
3. 设置窗口会自动打开。到「HHKB 键位」页，把 DIP 开关拨成和键盘背面一样的状态（默认是 Mac 模式：SW2 ON，其余 OFF）。

## 使用

| 操作 | 效果 |
|---|---|
| 按住 ◇（⌘）约 0.7 秒 | 显示速查表，松开即关闭 |
| 显示时再按住 ⇧ / ⌥ / ⌃ | 切换到 ⇧⌘、⌥⌘、⌃⌘ 等修饰层，键帽上的文字随之变化 |
| 双击 ◇，或在面板上点一下 | 固定面板：可以搜索、切换范围、点条目直接执行菜单命令 |
| 悬停列表条目 | 键盘上高亮要按的键（包括 ◇、Fn） |
| 悬停键帽 | 列表里高亮这个键在当前层的所有快捷键 |
| Esc / 点面板外 | 关闭 |

- **范围**：全部 / 应用（当前应用菜单）/ 系统（macOS 快捷键，会读取你在系统设置里改过的）/ 映射（你的改键规则）。
- **系统**里另有一组 Emacs 风格的文本编辑键（⌃A ⌃E ⌃K ⌃Y…），HHKB 的 Control 在 A 左边，用起来最顺手。
- 触发键（⌘ / ⌥ / ⌃）、按住时长、键盘配色（白 / 墨 / 雪 / 液态玻璃）、无刻或显示印字，都在「通用」里改。

## HHKB 适配

- 键位按 HHKB Professional 英文配列 1:1 绘制：15u × 5u；底排 Alt 1u、◇ 1.5u、空格 6u，左侧空 1.5u，右侧空 2.5u。
- **DIP 开关**：SW1/SW2 选模式（HHK / Win·Lite Ext / Mac），SW3 Delete→BS，SW4 左 ◇→Fn，SW5 Alt⇄◇，SW6 省电（不影响键位）。
- **Fn 层**按官方前沿印字内置：1–= → F1–F12，`\` → Ins，`` ` `` → Del，Tab → Caps，I/O/P → PrtSc/ScrLk/Pause（Mac 上等于 F13–F15），`[ ; ' /` → ↑←→↓，K/L/,/. → Home/PgUp/End/PgDn，H/J/N/M → 小键盘 * / + −，A/S/D/F → 音量−/+/静音/推出，Return → Enter，Esc → 电源。
- 用 HHKB 键位映射工具（Keymap Tool）改过键的话，在「HHKB 键位」里点对应的键，照着改普通层和 Fn 层即可（改过的键会显示橙点）。
- HHKB 的 Fn 在键盘内部处理，macOS 收不到，所以需要 Fn 的快捷键会写在键帽前沿，并在列表里带 **Fn** 标记。需要 Apple fn / 地球键的快捷键在 HHKB 上按不出来，列表里会显示 ⚠︎。

## 键位映射与 Karabiner 导入

在「键位映射」里打开 **启用内置键位映射**：

- **简单映射**（按键 → 按键）：用 macOS 自带的 `hidutil` 在硬件层完成，不需要装驱动。可以只作用于 HHKB（按 Vendor/Product ID 匹配）。
- **组合映射**（修饰键 + 按键 → 按键 / shell 命令，可按应用生效）和**单独按下**（如单按 Control → Esc）：用事件监听实现，对所有键盘生效。
- **从 Karabiner 导入**：自动读取 `~/.config/karabiner/karabiner.json`，可选 profile。也可以选 `assets/complex_modifications` 里的规则文件。能导入的有：
  - simple_modifications，以及 vendor_id 1278（HHKB）的设备规则
  - basic 规则：key_code + mandatory / optional 修饰键（含 any）→ 按键（可带修饰键、多个按键）或 shell_command
  - to_if_alone（修饰键单独按下）
  - frontmost_application_if / unless（按 Bundle ID）、device_if（HHKB）

  不支持的会在导入预览里逐条列出原因：鼠标键、变量、simultaneous、to_if_held_down、输入法切换等。
- 退出 Mukoku 时映射会自动撤销。**不要和 Karabiner-Elements 同时改键。** 如果只想让速查表显示 Karabiner 的规则，导入后保持“启用内置键位映射”关闭即可：检测到 Karabiner 在运行时，键位图会按导入的规则显示。

## 自检

「关于与自检」页会运行 50 项检查：键码表、HHKB 几何、DIP / Fn 层解析、菜单快捷键解码、Karabiner 导入、规则匹配、配置读写。编译后先看这里是不是全部通过。

## 故障排除

- **按住 ◇ 没反应**：确认辅助功能权限已开。重新编译或升级过的话，在权限列表里把 Mukoku 删掉再加回来。
- **某个应用没有快捷键**：少数应用（部分 Java / 游戏）不通过辅助功能提供菜单，读不到。
- **键盘行为异常**：菜单栏 › 关闭“启用内置键位映射”，或退出 Mukoku。如果 Mukoku 意外崩溃，hidutil 映射会留到注销为止，可以手动清除：
  ```bash
  hidutil property --set '{"UserKeyMapping":[]}'
  ```
- **密码框里组合映射不生效**：macOS 的安全输入会屏蔽所有事件监听，这是正常的。

## 代码结构

```
Mukoku/
├─ App/          MukokuApp（菜单栏、设置窗口）· AppState（中心状态、触发、映射调度）
├─ Model/        KeyCatalog（Karabiner 键名 ↔ macOS 键码 ↔ HID）· Modifiers · HHKBLayout（60 键几何）
│                Keymap（DIP / Fn 层解析）· Shortcut · RemapRules · KeyboardFace · AppConfig · SelfTest
├─ Services/     MenuShortcutReader（AX 读菜单）· KeyResolver · LayoutCharMap · SystemShortcuts
│                KarabinerImporter · HIDRemapper（hidutil）· RemapEngine（CGEventTap）· TriggerMonitor
├─ UI/           OverlayController（NSPanel + NSGlassEffectView）· CheatSheetView · KeyboardView · ShortcutListView
│  └─ Settings/  通用 · HHKB 键位（DIP 面板 + 键位编辑）· 键位映射 + Karabiner 导入 · 关于与自检
└─ Assets.xcassets
scripts/release.sh   发布版打包（arm64 · ad-hoc 签名 · zip）
```

配置保存在 `~/Library/Application Support/Mukoku/config.json`。

## 许可 / License

[MIT](LICENSE)
