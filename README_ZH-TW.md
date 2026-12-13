# DVC-Fast

**輕量級 Linux 圖形桌面一鍵部署與 SSH 互動控制面板**

[English](README.md) | **繁體中文** | [简体中文](README_ZH-CN.md)  
**概覽：** 一般模式 (Native) / Docker 模式（可多開） · Openbox / LXDE / XFCE4 · xRDP / TigerVNC / 瀏覽器 (noVNC + Caddy HTTPS) · 授權：[GPL-3.0](LICENSE)

`DVC-Fast` 提供零外部依賴的**三語 SSH 互動控制面板**（在終端機直接輸入 `sudo DVC-Fast`，類似 `3x-ui` 的操作體驗）與完整指令列參數，讓你在低配雲端主機上快速建置、切換與管理多臺輕量 Linux 遠端桌面。

---

## 專案說明與維護狀態

> [!IMPORTANT]
> * **原始開發語言**：本專案之原始內容、程式碼註解與開發脈絡皆基於**繁體中文**開發；若英文或其他語系開發者不方便直接處理，建議搭配 AI 工具輔助翻譯與理解。
> * **關於作者與專案更新**：因作者完全不懂英語與程式開發工作，本專案之開發工作**完全由 AI（例如 Google 等模型）完成**，因此本專案基本**永不維護、永不更新**，亦**無法接受任何 Issue 更改、功能請求或審查**。您仍可嘗試送出 Issue，但大概率不會獲得回應。如有任何重新開發或修改需求，請直接 **Fork（複製）本專案庫** 自行處理。

---

## 核心特色

- **本機 SSH 互動控制面板（`DVC-Fast` / `dvc-fast`）**：
  - 隨時在 SSH 輸入 `sudo DVC-Fast` 即可一站完成：快速建立新機、切換不同主機、管理在線主機與參數修改、切換一般／Docker 模式、清除資料／快取／卸載、更改語言與檢查更新。
  - **自動偵測模式與動態選單過濾**：自動辨識目前處於「尚未部署」、「一般模式 (Native)」或「Docker 模式（可多開）」，自動隱藏當前模式無效的功能項目。
- **三語終端選單（`1` English / `2` 繁體中文 / `3` 简体中文）**：
  - 首次啟動可選語系，亦可隨時於主選單更改並持久化保存，支援 `--lang en|zh-TW|zh-CN`。
- **雙部署模式**：
  - **1. 一般模式 (Native)**：直接部署於宿主機，記憶體開銷最低（推薦 1–2GB 小雞 VPS）。
  - **2. Docker 模式（可多開）**：單臺 VPS 可建立多組獨立容器實例，各自擁有獨立名稱、獨立埠號（跨實例自動防撞埠）、獨立家目錄資料卷與獨立憑證設定。
- **三款分級桌面 UI 自由選擇**：
  - **Openbox（極簡）**：約 120–180 MB RAM，預先配置 `tint2` 工作列、右鍵選單、檔案管理員與終端機。
  - **LXDE（輕量推薦）**：約 200–300 MB RAM，基於精簡 `lxde-core`。
  - **XFCE4（完整）**：約 350–500 MB RAM，自動移除容易鎖死遠端畫面的螢幕保護程式。
- **三種遠端連線協定 + 完整 Web HTTPS 憑證方案**：
  - **xRDP**：Windows 內建遠端桌面 (`mstsc`) / macOS Windows App 直連。
  - **VNC (TigerVNC)**：跨版本一致的 `Xtigervnc` 封裝並支援動態視窗縮放。
  - **Web (瀏覽器 noVNC)** 支援 **4 種 TLS 憑證模式**：
    1. **自簽憑證 HTTPS**（免域名、免 80 埠即開即用）
    2. **真實域名自動 HTTPS**（Caddy + Let's Encrypt 免費正式憑證與自動續簽）
    3. **公網 IP 正式憑證**（Caddy + Let's Encrypt 6 天 `shortlived` IP 憑證自動續簽）
    4. **純 HTTP**（適合 `127.0.0.1` SSH 通道或外接反向代理）
- **免預裝 `git` 一行遠端安裝 + 內建更新**：
  - 只需 `curl` 或 `wget` 即可自動拉取最新版本，並透過 `sudo DVC-Fast update` 無損更新腳本（不影響任何設定與使用者資料）。
- **實戰優化與安全防呆**：
  - 封鎖 Ubuntu Snap Firefox 並改裝 Mozilla 原生 `.deb` 版與無 GPU 策略調校、OOM 防護智慧 Swap (`vm.swappiness=20`)、`flock` 防併發虛擬音訊裝置（相容 PulseAudio / PipeWire-Pulse）、顯式 IPv4 綁定、Polkit 彈窗修正與自動停用 VPS 無用硬體服務（絕不當下停止 `NetworkManager`）。

---

## 系統與環境說明

> 我們在環境測試時，僅做了 Ubuntu 的測試；若是其他作業系統，請自行確認是否能夠正常運行。

---

## 快速開始

### 方式一：一行遠端安裝（免預裝 `git`，最推薦）

```bash
curl -fsSL https://raw.githubusercontent.com/sudo-brew-tea/DVC-Fast/main/scripts/bootstrap.sh | sudo bash
```

或指定特定 Release 版本（以 root 執行）：

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/sudo-brew-tea/DVC-Fast/main/scripts/bootstrap.sh) v1.1.0
```

安裝完成後，隨時在 SSH 輸入以下指令即可開啟控制面板：

```bash
sudo DVC-Fast
```

### 方式二：手動克隆倉庫

```bash
git clone https://github.com/sudo-brew-tea/DVC-Fast.git
cd DVC-Fast
sudo bash install.sh
```

### 方式三：非互動指令列部署範例

```bash
# 範例 A：一般模式 (Native) + LXDE + xRDP + SSH 通道純本機安全模式
sudo bash install.sh --non-interactive --lang zh-TW \
  --mode native --ui lxde --conn xrdp \
  --bind 127.0.0.1 --port 33899 --user dvcuser --auto-pass

# 範例 B：Docker 多開模式 + XFCE4 + Web 真實域名自動 HTTPS (Caddy)
printf '%s\n' 'MyStrong8' | sudo bash install.sh --non-interactive --lang zh-TW \
  --mode docker --instance desk1 --ui xfce4 --conn web \
  --web-tls-mode domain --web-domain desk.example.com --port 443 --pass-stdin

# 範例 C：Docker 多開模式 + Openbox + Web 公網 IP 憑證 (Caddy ACME)
sudo bash install.sh --non-interactive --lang zh-TW \
  --mode docker --instance desk2 --ui openbox --conn web \
  --web-tls-mode ip-cert --web-domain 203.0.113.10 --port 6443 --auto-pass
```

完整參數請執行 `bash install.sh --help` 查看。

---

## 遠端連線方式

### 公網模式 (`0.0.0.0`)
請務必於雲端廠商後台安全組放行所選的 TCP 埠（若使用 Caddy 真實域名或公網 IP 憑證，請一併放行 **TCP 80** 供 ACME 驗證）：
- **xRDP**：Windows 遠端桌面 (`mstsc`) / macOS Windows App 連線 `VPS_IP:埠號`（Session 選 `Xorg`）。
- **VNC**：TigerVNC / RealVNC Viewer 連線 `VPS_IP:埠號`。
- **Web**：瀏覽器開啟 `https://<域名或IP>/`（443 埠）或 `https://<域名或IP>:<埠號>/`。

### 純本機安全模式 (`127.0.0.1`，最推薦)
零公網暴露，先在本機終端建立 SSH 通道：

```bash
ssh -N -L 13389:127.0.0.1:33899 root@你的VPS_IP -p 22
```

再於本機連線 `127.0.0.1:13389`（Web 模式開啟 `http://127.0.0.1:16080/`）。

> **VNC / Web 密碼提示**：標準 VNC (`VncAuth`) 協定僅驗證密碼前 8 個字元。

---

## SSH 控制面板與管理指令 (`DVC-Fast`)

執行 `sudo DVC-Fast`（或 `sudo dvc-fast`）開啟互動面板，或直接使用子指令：

| 指令 | 功能說明 |
| :--- | :--- |
| `sudo DVC-Fast` | 開啟自動偵測模式的 SSH 互動控制面板 |
| `sudo DVC-Fast install` | 啟動部署精靈／快速建立新機 |
| `sudo DVC-Fast list` | 列出所有 Docker 主機實例、狀態、UI、協定與埠號 |
| `sudo DVC-Fast use <實例名>` | 切換目前操作的 Docker 主機 |
| `sudo DVC-Fast status [實例名]` | 查看詳細狀態、記憶體與連線資訊 |
| `sudo DVC-Fast start\|stop\|restart [實例名]` | 啟動／停止／重啟主機服務 |
| `sudo DVC-Fast reset-session [實例名]` | 強制重置卡死的桌面工作階段 |
| `sudo DVC-Fast fix-firefox [實例名]` | 強制關閉 Firefox 並刪除 `.parentlock` 鎖定檔 |
| `sudo DVC-Fast passwd [--stdin] [實例名]` | 修改桌面登入密碼 |
| `sudo DVC-Fast port [埠號] [IP] [實例名]` | 修改埠號、監聽模式或 Web HTTPS 憑證模式 |
| `sudo DVC-Fast logs [行數] [實例名]` | 查看最近服務、容器與 Caddy 日誌 |
| `sudo DVC-Fast delete <實例名> [--purge]` | 刪除單一 Docker 實例 |
| `sudo DVC-Fast update [版本\|main]` | 檢查並從 GitHub 更新腳本（免 `git`） |
| `sudo DVC-Fast lang [en\|zh-TW\|zh-CN]` | 切換終端介面語言 |
| `sudo DVC-Fast uninstall [--purge] [-y]` | 安全卸載 DVC-Fast |

---

## 專案目錄結構

```text
DVC-Fast/
├── install.sh                 # 核心部署入口（互動精靈 + CLI 參數 + --dry-run）
├── bin/
│   └── dvc-fast               # 統一 SSH 控制面板與 CLI（註冊為 DVC-Fast 與 dvc-fast）
├── lib/
│   ├── common.sh              # 共用常數、OS 偵測、參數驗證、全域／原生設定
│   ├── i18n.sh                # 三語介面引擎（1=en, 2=zh-TW, 3=zh-CN）
│   ├── caddy.sh               # Caddy 安裝與模組化域名／公網 IP 憑證管理
│   ├── instances.sh           # Docker 多實例註冊表、舊版遷移與模式自動偵測
│   ├── tui.sh                 # 零依賴純終端機互動精靈
│   ├── swap.sh                # OOM 防護智慧 Swap 與 swappiness 調校
│   ├── user.sh                # 桌面帳號與最小權限管理
│   ├── browser.sh             # Mozilla 原生 .deb Firefox（封鎖 Snap）與策略調校
│   ├── audio.sh               # flock 防併發無音效卡虛擬音訊裝置
│   ├── desktop.sh             # Openbox / LXDE / XFCE4 配置、Polkit 修正與去肥大
│   ├── conn_xrdp.sh           # xRDP 配置（INI 狀態機 + 顯式 IPv4）
│   ├── conn_vnc.sh            # TigerVNC 配置（Xtigervnc 封裝 + Restart=always）
│   ├── conn_web.sh            # noVNC + websockify + Caddy HTTPS 整合
│   ├── docker_mode.sh         # Docker Engine 安裝與多實例 Compose 管理
│   ├── firewall.sh            # UFW / iptables 防火牆管理（含 ACME 80 埠）
│   ├── verify.sh              # 部署後自檢（埠號／服務／Caddy）與連線摘要
│   ├── uninstall.sh           # 多實例與原生模式安全卸載模組
│   └── updater.sh             # 免 git Tarball 線上更新模組
├── docker/
│   ├── Dockerfile             # 多變體桌面映像（3 種 UI × 3 種協定）
│   ├── entrypoint.sh          # 無 systemd 容器入口與進程監管
│   └── dvc-set-password.sh    # stdin 免明文憑證注入工具
├── scripts/
│   ├── bootstrap.sh           # 免 git 一行遠端安裝引導腳本
│   └── lint.sh                # 語法、換行符與靜態規則檢查腳本
└── .github/workflows/ci.yml   # GitHub Actions 自動化驗證流水線
```

---

## 專案由來與命名說明

**D** — Discord · **VC** — Voice Chat（語音對話） · **Fast** — 快速部署

這個專案最早起於距離 `v1.0.0` 發佈大約 **7,000 小時以前**。當時為了讓語音對話在線時數衝上很高的紀錄，最初嘗試使用 Windows 雲端主機，但租用成本實在太過昂貴；後來改以輕量級 Linux 桌面搭配虛擬記憶體（Swap）與原生瀏覽器，讓最低規、每月僅需 **5～6 美元** 的入門 Linux VPS，也能流暢地在雲端透過瀏覽器手動進行語音對話。

它最早只是拼湊而成的一次性命令列指令（例如 5 GB Swap 加基礎桌面環境的一體包），一路慢慢演進成獨立腳本，最終整理成現在這套模組化、全自動的開源工具。為了兼顧通用性與合規安全，正式版 `DVC-Fast` 定位為**純粹、通用的輕量級 Linux 遠端桌面部署與管理工具**，**不包含任何自動登入、機器人或無人值守掛機腳本**，所有操作皆由使用者於遠端桌面內手動進行。

> [!WARNING]
> **語音房長時運行穩定性警告**：如果你真的想拿這個專案去做語音房使用，需要事先提醒你：最好請準備**至少兩臺位於不同地點、屬於不同廠商的主機**。以我們的實測來看，即使是全球最好的三大雲端服務商（**GCP**、**AWS**、**微軟 Azure**），都可能出現幾百小時內掉線，大約每 **2,000 小時**會出現一次穩定性問題，也不排除雲端服務商例行維護；因此絕不是一臺主機就能解決的，最起碼需要兩臺互為備援。至於較不穩定的小型主機商，甚至每幾百至幾千小時就可能會出現一次故障。
>
> **免責聲明**：如果真的要這麼做，請自行參閱 [Discord 安全中心（安全手冊）](https://discord.com/safety) 與 [Discord 服務條款](https://discord.com/terms) 並自行承擔相關責任。

---

## 授權條款與第三方元件聲明

### 專案授權
本專案採用 **GNU General Public License v3.0 (GPL-3.0)** 授權，詳見 [LICENSE](LICENSE)。

### 第三方元件聲明
`DVC-Fast` 僅為自動化部署與設定工具，**本倉庫未內嵌、修改或重新分發任何第三方軟體的二進位檔或原始碼**。部署過程中，所有軟體皆由使用者主機直接自各自官方套件庫（如 Ubuntu、Debian、Mozilla、Caddy、Docker）下載安裝，並各自受其上游授權協議規範，包含但不限於：

- **xRDP / xorgxrdp** — Apache License 2.0
- **TigerVNC** — GNU GPL v2.0
- **noVNC** — Mozilla Public License 2.0 (MPL-2.0)
- **websockify** — GNU LGPL v3.0
- **Caddy** — Apache License 2.0
- **Openbox / LXDE / XFCE4** — GNU GPL v2.0（及各子元件授權）
- **Mozilla Firefox** — Mozilla Public License 2.0 (MPL-2.0)
- **PulseAudio / PipeWire** — GNU LGPL v2.1+ / MIT
- **Google Noto CJK Fonts** — SIL Open Font License 1.1 (OFL-1.1)
- **Docker Engine** — Apache License 2.0

*注意：若您自行使用 `docker/Dockerfile` 建置映像並將成品公開分發至映像倉庫（如 Docker Hub / GHCR），需自行遵循容器內所含各上游套件之授權規定。*

### 商標與免責聲明
Ubuntu、Debian、Mozilla Firefox、Caddy、Docker 等名詞均為其各自擁有者之商標或註冊商標。本專案為獨立開源工具，與上述機構無任何從屬或官方背書關係；本軟體依 GPL-3.0 條款以「現狀（AS IS）」提供，不附帶任何明示或默示保證。
