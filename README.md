# ScreenDraw 屏幕画笔

驻留在系统托盘（Windows 右下角）或菜单栏（macOS 右上角）的小工具：点一下，就能在屏幕上随手画、画箭头和方块，方便截图、演示和沟通。

- 画笔：按住鼠标随手画，画什么都行
- 画笔、箭头、方块各有红、黄、蓝三种颜色
- 线条粗细分细、中、粗三档，默认中
- 方块边框可选实线或虚线
- 画完按 Esc，图形留在屏幕上，鼠标照常操作下面的程序
- 不联网，不需要任何权限

## 下载

到 [Releases](../../releases/latest) 页面下载：

| 系统 | 文件 | 用法 |
| --- | --- | --- |
| Windows 10/11 | `ScreenDraw-windows.exe` | 双击运行，不需要安装 |
| macOS 12 及以上 | `ScreenDraw-mac.zip` | 解压，把 `ScreenDraw.app` 拖进「应用程序」再打开 |

程序没有购买开发者签名，第一次打开系统会拦一下：

- Windows：出现「Windows 已保护你的电脑」时，点「更多信息」→「仍要运行」。
- macOS：提示无法打开时，到「系统设置 → 隐私与安全性」里点「仍要打开」。

## 用法

1. 点托盘或菜单栏里的图标，选「画笔」「画箭头」或「画方块」。
2. 在屏幕上按住鼠标拖动。
3. 按 Esc 结束画图。图形仍留在屏幕上，这时可以截图。
4. 不要了就在菜单里点「清空全部」。

颜色、粗细、方块边框的虚实也在同一个菜单里选。

## 快捷键

画图过程中：

| 按键 | 作用 |
| --- | --- |
| P | 画笔 |
| A | 画箭头 |
| R | 画方块 |
| 1 / 2 / 3 | 红 / 黄 / 蓝 |
| W | 粗细在细、中、粗之间轮流切换 |
| D | 方块边框在实线、虚线之间切换 |
| Ctrl+Z（macOS 为 ⌘Z） | 撤销上一个 |
| Delete（macOS 为 ⌫） | 清空全部 |
| Esc | 结束画图 |

随时可用的全局快捷键（开始或结束画图）：

| 系统 | 快捷键 |
| --- | --- |
| Windows | Ctrl+Alt+D |
| macOS | ⌃⌥A |

## 两个版本的差别

- macOS 版画图时菜单栏仍然可以点；Windows 版画图时画布盖住整个屏幕（包括任务栏），切换工具和颜色请用上面的按键。
- macOS 版在存在 `~/Projects/screen-draw/.dev` 目录时，会把屏幕上图形的位置写到其中的 `shapes.json`，方便让 AI 助手读到你画了什么；没有这个目录就什么都不写。

## 从源码编译

Windows（用系统自带的 .NET Framework 编译器，不需要另装开发工具）：

```
C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe /target:winexe /optimize+ /codepage:65001 /out:ScreenDraw.exe windows\ScreenDraw.cs
```

macOS（需要苹果命令行工具）：

```
bash mac/build.sh
```

发布新版本：在仓库的 Actions 页面手动运行 `release`，填上版本号（如 `v1.0.1`），或者推送 `v` 开头的标签；GitHub Actions 会自动编译两个版本并发布到 Releases。
