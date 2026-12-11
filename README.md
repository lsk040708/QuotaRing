# 余量环 · QuotaRing

原生 macOS 悬浮窗，把 Mac 电量、Codex 和 Antigravity 剩余配额放在一起。每周配额和 5 小时配额分别列出，点击圆环还能看到已用比例和重置倒计时。

**[下载 Mac 通用版](https://github.com/lsk040708/QuotaRing/releases/latest/download/QuotaRing-macOS.zip)**　·　[安装指南与预览](https://lsk040708.github.io/QuotaRing/)　·　[版本与校验值](https://github.com/lsk040708/QuotaRing/releases)

![余量环标准模式，使用演示数据](standard.png)

*图中使用演示数据。每个人看到的是自己电脑上已登录账号的读数。*

## 安装

1. 使用 macOS 14 或更高版本。下载 ZIP，解压后把「余量环.app」拖到「应用程序」。
2. 首次打开前请核对来源。本版为临时签名，未获 Apple 开发者 ID 签名和公证。若系统无法验证开发者，请先阅读 [Apple 安全说明](https://support.apple.com/zh-cn/102445)。仅在确认信任此版本后，才到「系统设置 → 隐私与安全性」为这个应用选择「仍要打开」。也可以选择下方的源码构建方式。
3. 打开余量环，拖动顶部调整位置。用菜单栏圆环或者右上角的省略号切换精简、置顶、隐藏和退出。不会自动设置开机启动。

## 窗口里的数字

| 区域 | 数据来源 | 刷新方式 |
| --- | --- | --- |
| Mac | macOS 电源服务。没有内置电池时显示横线 | 电源通知，另每 30 秒复查 |
| Codex | 本机已登录的 ChatGPT、Codex 桌面客户端或 Codex CLI | 接收额度通知，正常时每 30 秒主动查询，失败时 60 秒后重试 |
| Antigravity | 正在运行且已登录的本机 Antigravity 语言服务 | 每 15 秒查询一次，实际更新受客户端缓存影响 |

Codex 优先将周配额放在圆环里。仅有 5 小时配额时，圆环会标注 5 小时。Antigravity 下的 Gemini 和「Claude 与 GPT」分别显示每周及 5 小时剩余，它们与独立网站的订阅分开计算。缺失的窗口不互相替代。到期后等待服务确认新读数，所有时间按 Mac 本地时区显示。

![精简模式，使用演示数据](compact.png)

## 未显示配额时

- **Codex**　确认在同一台 Mac 上登录了支持配额查询的账号。余量环会在常见的应用位置、Homebrew 和用户本地路径中查找 Codex。仅使用 API 密钥时可能没有订阅额度数据。
- **Antigravity**　启动客户端、登录并点刷新。使用的是本机回环接口，客户端升级可能改变接口或字段。部分 IDE 版本可能不支持该汇总。
- **数据暂不可用**　点窗口右上角的下箭头查看详情。还可点刷新按钮立即重试。无数据时不会假定剩余 100%。

## 隐私

程序调用本机 [Codex app-server](https://developers.openai.com/codex/app-server/) 的额度查询功能，由 Codex 客户端负责账号通信。Antigravity 连接信息从当前用户的本机服务描述文件读取，校验进程后仅向 127.0.0.1 请求配额，不跟随 HTTP 重定向。不需要把账号、密钥或登录文件提交到项目，也不向项目作者发送额度。应用持久保存的内容为窗口偏好。下载页是静态说明页，实际监测在使用者自己的 Mac 上完成。

## 从源码构建

安装 Xcode 命令行工具和支持 Swift 5 语言模式的现代 Swift 编译器。无需第三方依赖。

```sh
git clone https://github.com/lsk040708/QuotaRing.git
cd QuotaRing
zsh build.sh
open 余量环.app
```

脚本先运行本地解析测试，再构建本机架构的应用。使用 `zsh build.sh --universal` 可生成 arm64 与 x86_64 双架构版本。可用 `.build/test --live` 手动验证两个已登录服务。使用 `余量环.app/Contents/MacOS/QuotaRing --preview --sample` 生成演示截图，单独使用 `--preview` 会在当前目录保存真实读数，请勿将其公开提交。

## 使用范围

欢迎下载、安装并在自己的 Mac 上运行本工具。软件及源码的其他权利由作者保留。项目与 Apple、OpenAI、Google、Anthropic 无隶属关系。
