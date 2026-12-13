# DVC-Fast

**轻量级 Linux 图形桌面一键部署与 SSH 交互控制面板**

[English](README.md) | [繁體中文](README_ZH-TW.md) | **简体中文**  
**概览：** 一般模式 (Native) / Docker 模式（可多开） · Openbox / LXDE / XFCE4 · xRDP / TigerVNC / 浏览器 (noVNC + Caddy HTTPS) · 授权：[GPL-3.0](LICENSE)

`DVC-Fast` 提供零外部依赖的**三语 SSH 交互控制面板**（在终端直接输入 `sudo DVC-Fast`，类似 `3x-ui` 的操作体验）与完整命令行参数，让你在低配云端主机上快速部署、切换与管理多台轻量 Linux 远程桌面。

---

## 项目说明与维护状态

> [!IMPORTANT]
> * **原始开发语言**：本项目的原始内容、代码注释与开发脉络均基于**繁体中文**开发；若英文或其他语系开发者不方便直接处理，建议搭配 AI 工具辅助翻译与理解。
> * **关于作者与项目更新**：因作者完全不懂英语及程序开发工作，本项目的开发工作**完全由 AI（例如 Google 等模型）完成**，因此本项目基本**永不维护、永不更新**，亦**无法接受任何 Issue 更改、功能请求或审查**。您仍可尝试提交 Issue，但大概率不会获得回应。如有任何重新开发或修改需求，请直接 **Fork（复制）本项目仓库** 自行处理。

---

## 核心特色

- **本地 SSH 交互控制面板（`DVC-Fast` / `dvc-fast`）**：
  - 随时在 SSH 输入 `sudo DVC-Fast` 即可一站完成：快速创建新机、切换不同主机、管理在线主机与参数修改、切换一般／Docker 模式、清除数据／缓存／卸载、更改语言与检查更新。
  - **自动检测模式与动态菜单过滤**：自动识别当前处于「尚未部署」、「一般模式 (Native)」或「Docker 模式（可多开）」，自动隐藏当前模式无效的功能选项。
- **三语终端菜单（`1` English / `2` 繁體中文 / `3` 简体中文）**：
  - 首次启动可选语言，也可随时在主菜单更改并持久化保存，支持 `--lang en|zh-TW|zh-CN`。
- **双部署模式**：
  - **1. 一般模式 (Native)**：直接部署于宿主机，内存开销最低（推荐 1–2GB VPS）。
  - **2. Docker 模式（可多开）**：单台 VPS 可创建多组独立容器实例，各自拥有独立名称、独立端口（跨实例自动防撞端口）、独立家目录数据卷与独立证书配置。
- **三款分级桌面 UI 自由选择**：
  - **Openbox（极简）**：约 120–180 MB RAM，预先配置 `tint2` 任务栏、右键菜单、文件管理器与终端。
  - **LXDE（轻量推荐）**：约 200–300 MB RAM，基于精简 `lxde-core`。
  - **XFCE4（完整）**：约 350–500 MB RAM，自动移除容易锁死远程画面的屏幕保护程序。
- **三种远程连接协议 + 完整 Web HTTPS 证书方案**：
  - **xRDP**：Windows 内置远程桌面 (`mstsc`) / macOS Windows App 直连。
  - **VNC (TigerVNC)**：跨版本一致的 `Xtigervnc` 封装并支持动态窗口缩放。
  - **Web（浏览器 noVNC）** 支持 **4 种 TLS 证书模式**：
    1. **自签证书 HTTPS**（免域名、免 80 端口即开即用）
    2. **真实域名自动 HTTPS**（Caddy + Let's Encrypt 免费正式证书与自动续签）
    3. **公网 IP 正式证书**（Caddy + Let's Encrypt 6 天 `shortlived` IP 证书自动续签）
    4. **纯 HTTP**（适合 `127.0.0.1` SSH 隧道或外接反向代理）
- **免预装 `git` 一行远程安装 + 内置更新**：
  - 只需 `curl` 或 `wget` 即可自动拉取最新版本，并通过 `sudo DVC-Fast update` 无损更新脚本（不影响任何配置与用户数据）。
- **实战优化与安全防呆**：
  - 封锁 Ubuntu Snap Firefox 并改装 Mozilla 原生 `.deb` 版与无 GPU 策略调优、OOM 防护智能 Swap (`vm.swappiness=20`)、`flock` 防并发虚拟音频设备（兼容 PulseAudio / PipeWire-Pulse）、显式 IPv4 绑定、Polkit 弹窗修复与自动停用 VPS 无用硬件服务（绝不当下停止 `NetworkManager`）。

---

## 系统与环境说明

> 我们在环境测试时，仅做了 Ubuntu 的测试；若是其他操作系统，请自行确认是否能够正常运行。

---

## 快速开始

### 方式一：一行远程安装（免预装 `git`，最推荐）

```bash
curl -fsSL https://raw.githubusercontent.com/sudo-brew-tea/DVC-Fast/main/scripts/bootstrap.sh | sudo bash
```

或指定特定 Release 版本（以 root 执行）：

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/sudo-brew-tea/DVC-Fast/main/scripts/bootstrap.sh) v1.1.0
```

安装完成后，随时在 SSH 输入以下指令即可打开控制面板：

```bash
sudo DVC-Fast
```

### 方式二：手动克隆仓库

```bash
git clone https://github.com/sudo-brew-tea/DVC-Fast.git
cd DVC-Fast
sudo bash install.sh
```

### 方式三：非交互命令行部署示例

```bash
# 示例 A：一般模式 (Native) + LXDE + xRDP + SSH 隧道纯本地安全模式
sudo bash install.sh --non-interactive --lang zh-CN \
  --mode native --ui lxde --conn xrdp \
  --bind 127.0.0.1 --port 33899 --user dvcuser --auto-pass

# 示例 B：Docker 多开模式 + XFCE4 + Web 真实域名自动 HTTPS (Caddy)
printf '%s\n' 'MyStrong8' | sudo bash install.sh --non-interactive --lang zh-CN \
  --mode docker --instance desk1 --ui xfce4 --conn web \
  --web-tls-mode domain --web-domain desk.example.com --port 443 --pass-stdin

# 示例 C：Docker 多开模式 + Openbox + Web 公网 IP 证书 (Caddy ACME)
sudo bash install.sh --non-interactive --lang zh-CN \
  --mode docker --instance desk2 --ui openbox --conn web \
  --web-tls-mode ip-cert --web-domain 203.0.113.10 --port 6443 --auto-pass
```

完整参数请执行 `bash install.sh --help` 查看。

---

## 远程连接方式

### 公网模式 (`0.0.0.0`)
请务必在云服务商后台安全组放行所选的 TCP 端口（若使用 Caddy 真实域名或公网 IP 证书，请一并放行 **TCP 80** 供 ACME 验证）：
- **xRDP**：Windows 远程桌面 (`mstsc`) / macOS Windows App 连接 `VPS_IP:端口`（Session 选 `Xorg`）。
- **VNC**：TigerVNC / RealVNC Viewer 连接 `VPS_IP:端口`。
- **Web**：浏览器打开 `https://<域名或IP>/`（443 端口）或 `https://<域名或IP>:<端口>/`。

### 纯本地安全模式 (`127.0.0.1`，最推荐)
零公网暴露，先在本地终端建立 SSH 隧道：

```bash
ssh -N -L 13389:127.0.0.1:33899 root@你的VPS_IP -p 22
```

再于本地连接 `127.0.0.1:13389`（Web 模式打开 `http://127.0.0.1:16080/`）。

> **VNC / Web 密码提示**：标准 VNC (`VncAuth`) 协议仅验证密码前 8 个字符。

---

## SSH 控制面板与管理指令 (`DVC-Fast`)

执行 `sudo DVC-Fast`（或 `sudo dvc-fast`）打开交互面板，或直接使用子指令：

| 指令 | 功能说明 |
| :--- | :--- |
| `sudo DVC-Fast` | 打开自动检测模式的 SSH 交互控制面板 |
| `sudo DVC-Fast install` | 启动部署向导／快速创建新机 |
| `sudo DVC-Fast list` | 列出所有 Docker 主机实例、状态、UI、协议与端口 |
| `sudo DVC-Fast use <实例名>` | 切换当前操作的 Docker 主机 |
| `sudo DVC-Fast status [实例名]` | 查看详细状态、内存与连接信息 |
| `sudo DVC-Fast start\|stop\|restart [实例名]` | 启动／停止／重启主机服务 |
| `sudo DVC-Fast reset-session [实例名]` | 强制重置卡死的桌面会话 |
| `sudo DVC-Fast fix-firefox [实例名]` | 强制关闭 Firefox 并删除 `.parentlock` 锁定文件 |
| `sudo DVC-Fast passwd [--stdin] [实例名]` | 修改桌面登录密码 |
| `sudo DVC-Fast port [端口] [IP] [实例名]` | 修改端口、监听模式或 Web HTTPS 证书模式 |
| `sudo DVC-Fast logs [行数] [实例名]` | 查看最近服务、容器与 Caddy 日志 |
| `sudo DVC-Fast delete <实例名> [--purge]` | 删除单个 Docker 实例 |
| `sudo DVC-Fast update [版本\|main]` | 检查并从 GitHub 更新脚本（免 `git`） |
| `sudo DVC-Fast lang [en\|zh-TW\|zh-CN]` | 切换终端界面语言 |
| `sudo DVC-Fast uninstall [--purge] [-y]` | 安全卸载 DVC-Fast |

---

## 项目目录结构

```text
DVC-Fast/
├── install.sh                 # 核心部署入口（交互向导 + CLI 参数 + --dry-run）
├── bin/
│   └── dvc-fast               # 统一 SSH 控制面板与 CLI（注册为 DVC-Fast 与 dvc-fast）
├── lib/
│   ├── common.sh              # 公共常量、OS 检测、参数校验、全局／原生配置
│   ├── i18n.sh                # 三语界面引擎（1=en, 2=zh-TW, 3=zh-CN）
│   ├── caddy.sh               # Caddy 安装与模块化域名／公网 IP 证书管理
│   ├── instances.sh           # Docker 多实例注册表、旧版迁移与模式自动检测
│   ├── tui.sh                 # 零依赖纯终端交互向导
│   ├── swap.sh                # OOM 防护智能 Swap 与 swappiness 调优
│   ├── user.sh                # 桌面账号与最小权限管理
│   ├── browser.sh             # Mozilla 原生 .deb Firefox（封锁 Snap）与策略调优
│   ├── audio.sh               # flock 防并发无声卡虚拟音频设备
│   ├── desktop.sh             # Openbox / LXDE / XFCE4 配置、Polkit 修复与精简
│   ├── conn_xrdp.sh           # xRDP 配置（INI 状态机 + 显式 IPv4）
│   ├── conn_vnc.sh            # TigerVNC 配置（Xtigervnc 封装 + Restart=always）
│   ├── conn_web.sh            # noVNC + websockify + Caddy HTTPS 整合
│   ├── docker_mode.sh         # Docker Engine 安装与多实例 Compose 管理
│   ├── firewall.sh            # UFW / iptables 防火墙管理（含 ACME 80 端口）
│   ├── verify.sh              # 部署后自检（端口／服务／Caddy）与连接摘要
│   ├── uninstall.sh           # 多实例与原生模式安全卸载模块
│   └── updater.sh             # 免 git Tarball 在线更新模块
├── docker/
│   ├── Dockerfile             # 多变体桌面镜像（3 种 UI × 3 种协议）
│   ├── entrypoint.sh          # 无 systemd 容器入口与进程监管
│   └── dvc-set-password.sh    # stdin 免明文凭据注入工具
├── scripts/
│   ├── bootstrap.sh           # 免 git 一行远程安装引导脚本
│   └── lint.sh                # 语法、换行符与静态规则检查脚本
└── .github/workflows/ci.yml   # GitHub Actions 自动化验证流水线
```

---

## 项目由来与命名说明

**D** — Discord · **VC** — Voice Chat（语音对话） · **Fast** — 快速部署

这个项目最早起于距离 `v1.0.0` 发布大约 **7,000 小时以前**。当时为了让语音对话在线时长突破到很高的纪录，最初尝试使用 Windows 云端主机，但租用成本实在太过昂贵；后来改用轻量级 Linux 桌面搭配虚拟内存（Swap）与原生浏览器，让最低配、每月仅需 **5～6 美元** 的入门 Linux VPS，也能流畅地在云端通过浏览器手动进行语音对话。

它最早只是拼凑而成的一次性命令行指令（例如 5 GB Swap 加基础桌面环境的一体包），一路慢慢演进成独立脚本，最终整理成现在这套模块化、全自动的开源工具。为了兼顾通用性与合规安全，正式版 `DVC-Fast` 定位为**纯粹、通用的轻量级 Linux 远程桌面部署与管理工具**，**不包含任何自动登录、机器人或无人值守挂机脚本**，所有操作均由用户在远程桌面内手动进行。

> [!WARNING]
> **语音房长时运行稳定性警告**：如果你真的想拿这个项目去做语音房使用，需要事先提醒你：最好请准备**至少两台位于不同地点、属于不同厂商的主机**。以我们的实测来看，即使是全球最好的三大云服务商（**GCP**、**AWS**、**微软 Azure**），都可能出现几百小时内掉线，大约每 **2,000 小时**会出现一次稳定性问题，也不排除云服务商例行维护；因此绝不是一台主机就能解决的，最起码需要两台互为备援。至于较不稳定的小型主机商，甚至每几百至几千小时就可能会出现一次故障。
>
> **免责声明**：如果真的要这么做，请自行参阅 [Discord 安全中心（安全手册）](https://discord.com/safety) 与 [Discord 服务条款](https://discord.com/terms) 并自行承担相关责任。

---

## 授权条款与第三方组件声明

### 项目授权
本项目采用 **GNU General Public License v3.0 (GPL-3.0)** 授权，详见 [LICENSE](LICENSE)。

### 第三方组件声明
`DVC-Fast` 仅为自动化部署与配置工具，**本仓库未内嵌、修改或重新分发任何第三方软件的二进制文件或源码**。部署过程中，所有软件均由用户主机直接从各自官方软件源（如 Ubuntu、Debian、Mozilla、Caddy、Docker）下载安装，并各自受其上游授权协议规范，包括但不限于：

- **xRDP / xorgxrdp** — Apache License 2.0
- **TigerVNC** — GNU GPL v2.0
- **noVNC** — Mozilla Public License 2.0 (MPL-2.0)
- **websockify** — GNU LGPL v3.0
- **Caddy** — Apache License 2.0
- **Openbox / LXDE / XFCE4** — GNU GPL v2.0（及各子组件授权）
- **Mozilla Firefox** — Mozilla Public License 2.0 (MPL-2.0)
- **PulseAudio / PipeWire** — GNU LGPL v2.1+ / MIT
- **Google Noto CJK Fonts** — SIL Open Font License 1.1 (OFL-1.1)
- **Docker Engine** — Apache License 2.0

*注意：若您自行使用 `docker/Dockerfile` 构建镜像并将成品公开分发至镜像仓库（如 Docker Hub / GHCR），需自行遵循容器内所含各上游软件包之授权规定。*

### 商标与免责声明
Ubuntu、Debian、Mozilla Firefox、Caddy、Docker 等名称均为其各自拥有者之商标或注册商标。本项目为独立开源工具，与上述机构无任何从属或官方背书关系；本软件依 GPL-3.0 条款按「现状（AS IS）」提供，不附带任何明示或默示保证。
