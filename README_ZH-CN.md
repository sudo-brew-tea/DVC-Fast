# DVC-Fast

**轻量级 Linux 图形桌面一键部署与管理工具**

[English](README.md) | [繁體中文](README_ZH-TW.md) | **简体中文**  
**概览：** Native / Docker 双模式 · Openbox / LXDE / XFCE4 · xRDP / TigerVNC / 浏览器 (noVNC) · 授权：[GPL-3.0](LICENSE)

`DVC-Fast` 提供**纯终端交互菜单**与**命令行自动化参数**，让你在低配云端主机上快速部署干净、安全、可自选 UI 与连接协议的 Linux 远程桌面环境，同时内置日常运维指令 `dvc-fast`。

---

## 项目说明与维护状态

> [!IMPORTANT]
> * **原始开发语言**：本项目的原始内容、代码注释与开发脉络均基于**繁体中文**开发；若英文或其他语系开发者不方便直接处理，建议搭配 AI 工具辅助翻译与理解。
> * **关于作者与项目更新**：因作者完全不懂英语及程序开发工作，本项目的开发工作**完全由 AI（例如 Google 等模型）完成**，因此本项目基本**永不维护、永不更新**，亦**无法接受任何 Issue 更改、功能请求或审查**。您仍可尝试提交 Issue，但大概率不会获得回应。如有任何重新开发或修改需求，请直接 **Fork（复制）本项目仓库** 自行处理。

---

## 核心特色

- **纯终端交互菜单**：零外部 TUI 套件依赖，通过 SSH 即可一步步选择所有项目；亦完整支持 `--non-interactive` 命令行参数与 `--dry-run` 预演验证。
- **三款分级桌面 UI 自由选择**：
  - **Openbox（极简）**：约 120–180 MB RAM，预先配置 `tint2` 任务栏、右键菜单、文件管理器与终端，开箱即用。
  - **LXDE（轻量推荐）**：约 200–300 MB RAM，基于精简 `lxde-core`，稳定省资源。
  - **XFCE4（完整）**：约 350–500 MB RAM，操作体验完整，自动移除容易锁死远程画面的屏幕保护程序。
- **三种远程连接协议**：
  - **xRDP**：Windows 内置远程桌面 (`mstsc`) / macOS Windows App 直连，流畅度最佳。
  - **VNC (TigerVNC)**：跨平台轻量直连，采用跨版本一致的 `Xtigervnc` 封装并支持动态窗口缩放。
  - **Web（浏览器远程桌面）**：内部 `127.0.0.1` TigerVNC + `noVNC` + `websockify`，免安装任何软件开浏览器即可连接，并支持自动生成自签 HTTPS/TLS 证书与浏览器窗口自适应分辨率。
- **Native / Docker 双模式对等支持**：
  - **原生模式 (Native)**：直接部署于宿主机，内存开销最低。
  - **Docker 模式**：使用项目内置多变体 `Dockerfile` 与 `docker compose` 隔离环境（含 `shm_size: 1gb` 防浏览器标签页崩溃、家目录持久化、零明文密码环境变量）。
- **实战优化与安全防呆**：
  - 自动封锁 Ubuntu Snap 过渡版 Firefox，改装 Mozilla 官方原生 `.deb` 版并应用无 GPU 远程桌面性能策略。
  - 智能 Swap 检查（防卸载触发 OOM）与 `vm.swappiness=20` 调优。
  - 虚拟音频设备（Dummy Audio Sink），兼容 PulseAudio 与 PipeWire-Pulse，避免无声卡 VPS 跑网页影音异常。
  - 显式 IPv4 绑定（完整兼容停用 IPv6 的主机）、自动停用 VPS 无用硬件服务（且绝不当下中断 `NetworkManager` 影响 SSH）、Polkit 弹窗修复与部署后自动自检。

---

## 系统与环境说明

> 我们在环境测试时，仅做了 Ubuntu 的测试；若是其他操作系统，请自行确认是否能够正常运行。

---

## 快速开始

### 1. 下载并启动交互菜单（推荐）

```bash
git clone https://github.com/sudo-brew-tea/DVC-Fast.git
cd DVC-Fast
sudo bash install.sh
```

交互菜单将依次引导配置：
1. **部署模式**：原生模式 (`native`) / Docker 模式 (`docker`)
2. **图形桌面 UI**：`Openbox` / `LXDE` / `XFCE4`
3. **远程连接模式**：`xRDP` / `VNC` / `Web（浏览器）`
4. **网络与安全**：监听地址（`0.0.0.0` 公网 / `127.0.0.1` SSH 隧道）、自定义端口、Web 自签 HTTPS、初始分辨率
5. **账号与密码**：自定义非 root 账号、自动生成随机强密码或手动隐藏输入、最小权限 `sudo` 开关
6. **系统附属组件**：智能 Swap 大小、原生 `.deb` Firefox、虚拟音频设备

### 2. 非交互命令行部署示例

```bash
# 示例 A：原生模式 + LXDE + xRDP + SSH 隧道纯本地安全模式（自动生成密码）
sudo bash install.sh --non-interactive \
  --mode native --ui lxde --conn xrdp \
  --bind 127.0.0.1 --port 33899 --user dvcuser --auto-pass

# 示例 B：Docker 模式 + XFCE4 + 浏览器远程桌面 (HTTPS) + 自定义端口 6443
printf '%s\n' 'MyStrong8' | sudo bash install.sh --non-interactive \
  --mode docker --ui xfce4 --conn web \
  --bind 0.0.0.0 --port 6443 --web-tls true --pass-stdin

# 示例 C：仅验证环境与参数（不修改主机）
bash install.sh --non-interactive --dry-run \
  --mode native --ui openbox --conn vnc --port 59011 --auto-pass
```

完整参数请执行 `bash install.sh --help` 查看。

---

## 远程连接方式

### 公网模式 (`0.0.0.0`)
请务必在云服务商后台（安全组 / 防火墙）放行你设置的 TCP 端口：
- **xRDP**：打开 Windows「远程桌面连接」或 macOS「Windows App」，输入 `VPS_IP:端口`，Session 选 `Xorg`。
- **VNC**：使用 TigerVNC / RealVNC Viewer 连接 `VPS_IP:端口`。
- **Web**：浏览器打开 `https://VPS_IP:端口/`（如使用自签证书，首次点击「高级 → 继续前往」即可）。

### 纯本地安全模式 (`127.0.0.1`，最推荐)
不对外暴露任何远程桌面端口，先在本地终端建立 SSH 加密隧道：

```bash
# 以 xRDP (端口 33899) 为例：
ssh -N -L 13389:127.0.0.1:33899 root@你的VPS_IP -p 22
```

接着本地客户端直接连接 `127.0.0.1:13389` 即可（Web 模式则打开 `http://127.0.0.1:16080/`）。

> **VNC / Web 密码提示**：标准 VNC (`VncAuth`) 协议仅验证密码前 8 个字符，部署完成界面与交互向导均会明确提醒。

---

## 日常运维工具 (`dvc-fast`)

安装完成后会自动注册全局指令 `dvc-fast`，执行 `sudo dvc-fast` 即可进入交互管理菜单，或直接使用子指令：

| 指令 | 功能说明 |
| :--- | :--- |
| `sudo dvc-fast` | 打开交互式运维管理菜单 |
| `sudo dvc-fast status` | 查看部署模式、监听端口、服务状态、内存与连接信息 |
| `sudo dvc-fast restart` | 重新启动远程桌面服务（兼容 Native 与 Docker） |
| `sudo dvc-fast reset-session` | 强制重置卡死的桌面会话（解决黑屏／冻结） |
| `sudo dvc-fast fix-firefox` | 强制结束卡死的 Firefox 并清除 `.parentlock` 锁定文件 |
| `sudo dvc-fast passwd [--stdin]` | 修改登录密码（同时同步 Linux / VNC / Docker 凭据） |
| `sudo dvc-fast port <端口> [IP]` | 即时切换端口或 `0.0.0.0` / `127.0.0.1` 并更新防火墙 |
| `sudo dvc-fast logs [行数]` | 查看最近服务日志 |
| `sudo dvc-fast reconfigure` | 重新启动安装向导（切换 UI、协议或 Native/Docker 模式） |
| `sudo dvc-fast uninstall [--purge] [-y]` | 安全卸载 DVC-Fast（加 `--purge` 一并删除数据目录） |

---

## 项目目录结构

```text
DVC-Fast/
├── install.sh                 # 主部署入口（交互菜单 + CLI 参数 + --dry-run）
├── bin/
│   └── dvc-fast               # 全局运维管理 CLI 与交互菜单
├── lib/
│   ├── common.sh              # 公共常量、OS 检测、参数校验、配置持久化
│   ├── tui.sh                 # 零依赖纯终端交互向导
│   ├── swap.sh                # 智能 Swap 管理（OOM 防护 + swappiness）
│   ├── user.sh                # 桌面账号与最小权限管理
│   ├── browser.sh             # Mozilla 原生 .deb Firefox（封锁 Snap）与策略调优
│   ├── audio.sh               # 无声卡虚拟音频 (Dummy Audio Sink)
│   ├── desktop.sh             # Openbox / LXDE / XFCE4 配置、Polkit 修复与精简
│   ├── conn_xrdp.sh           # xRDP 配置（awk 状态机 + IPv4 显式绑定）
│   ├── conn_vnc.sh            # TigerVNC 配置（跨版本 Xtigervnc 封装）
│   ├── conn_web.sh            # noVNC + websockify + 自动自签 HTTPS
│   ├── docker_mode.sh         # Docker Engine 安装与 Compose 生命周期管理
│   ├── firewall.sh            # UFW / iptables 防火墙管理
│   ├── verify.sh              # 部署后自检与连接信息摘要
│   └── uninstall.sh           # 安全卸载模块
├── docker/
│   ├── Dockerfile             # 多变体桌面镜像（3 种 UI × 3 种协议）
│   ├── entrypoint.sh          # 无 systemd 容器入口与进程监管
│   └── dvc-set-password.sh    # stdin 免明文凭据注入工具
├── scripts/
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
`DVC-Fast` 仅为自动化部署与配置工具，**本仓库未内嵌、修改或重新分发任何第三方软件的二进制文件或源码**。部署过程中，所有软件均由用户主机直接从各自官方软件源（如 Ubuntu、Debian、Mozilla、Docker）下载安装，并各自受其上游授权协议规范，包括但不限于：

- **xRDP / xorgxrdp** — Apache License 2.0
- **TigerVNC** — GNU GPL v2.0
- **noVNC** — Mozilla Public License 2.0 (MPL-2.0)
- **websockify** — GNU LGPL v3.0
- **Openbox / LXDE / XFCE4** — GNU GPL v2.0（及各子组件授权）
- **Mozilla Firefox** — Mozilla Public License 2.0 (MPL-2.0)
- **PulseAudio / PipeWire** — GNU LGPL v2.1+ / MIT
- **Google Noto CJK Fonts** — SIL Open Font License 1.1 (OFL-1.1)
- **Docker Engine** — Apache License 2.0

*注意：若您自行使用 `docker/Dockerfile` 构建镜像并将成品公开分发至镜像仓库（如 Docker Hub / GHCR），需自行遵循容器内所含各上游软件包之授权规定。*

### 商标与免责声明
Ubuntu、Debian、Mozilla Firefox、Docker 等名称均为其各自拥有者之商标或注册商标。本项目为独立开源工具，与上述机构无任何从属或官方背书关系；本软件依 GPL-3.0 条款按「现状（AS IS）」提供，不附带任何明示或默示保证。
