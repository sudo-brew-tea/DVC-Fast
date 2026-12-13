# DVC-Fast

**輕量級 Linux 圖形桌面一鍵部署與管理工具**

[English](README.md) | **繁體中文** | [简体中文](README_ZH-CN.md)  
**概覽：** Native / Docker 雙模式 · Openbox / LXDE / XFCE4 · xRDP / TigerVNC / 瀏覽器 (noVNC) · 授權：[GPL-3.0](LICENSE)

`DVC-Fast` 提供**純終端機互動選單**與**指令列自動化參數**，讓你在低配雲端主機上快速建置乾淨、安全、可自選 UI 與連線協定的 Linux 遠端桌面環境，同時內建日常維運指令 `dvc-fast`。

---

## 專案說明與維護狀態

> [!IMPORTANT]
> * **原始開發語言**：本專案之原始內容、程式碼註解與開發脈絡皆基於**繁體中文**開發；若英文或其他語系開發者不方便直接處理，建議搭配 AI 工具輔助翻譯與理解。
> * **關於作者與專案更新**：因作者完全不懂英語與程式開發工作，本專案之開發工作**完全由 AI（例如 Google 等模型）完成**，因此本專案基本**永不維護、永不更新**，亦**無法接受任何 Issue 更改、功能請求或審查**。您仍可嘗試送出 Issue，但大概率不會獲得回應。如有任何重新開發或修改需求，請直接 **Fork（複製）本專案庫** 自行處理。

---

## 核心特色

- **純終端機互動選單**：零外部 TUI 套件依賴，透過 SSH 即可一步步選擇所有項目；亦完整支援 `--non-interactive` 指令列參數與 `--dry-run` 預演驗證。
- **三款分級桌面 UI 自由選擇**：
  - **Openbox（極簡）**：約 120–180 MB RAM，預先配置 `tint2` 工作列、右鍵選單、檔案管理員與終端機，開箱即用。
  - **LXDE（輕量推薦）**：約 200–300 MB RAM，基於精簡 `lxde-core`，穩定省資源。
  - **XFCE4（完整）**：約 350–500 MB RAM，操作體驗完整，自動移除容易鎖死遠端畫面的螢幕保護程式。
- **三種遠端連線協定**：
  - **xRDP**：Windows 內建遠端桌面 (`mstsc`) / macOS Windows App 直連，流暢度最佳。
  - **VNC (TigerVNC)**：跨平台輕量直連，採用跨版本一致的 `Xtigervnc` 封裝並支援動態視窗縮放。
  - **Web (瀏覽器遠端桌面)**：內部 `127.0.0.1` TigerVNC + `noVNC` + `websockify`，免安裝任何軟體開瀏覽器即可連線，並支援自動產生自簽 HTTPS/TLS 憑證與瀏覽器視窗自適應解析度。
- **Native / Docker 雙模式對等支援**：
  - **原生模式 (Native)**：直接部署於宿主機，記憶體開銷最低。
  - **Docker 模式**：使用專案內建多變體 `Dockerfile` 與 `docker compose` 隔離環境（含 `shm_size: 1gb` 防瀏覽器分頁崩潰、家目錄持久化、零明文密碼環境變數）。
- **實戰優化與安全防呆**：
  - 自動封鎖 Ubuntu Snap 過渡版 Firefox，改裝 Mozilla 官方原生 `.deb` 繁體中文版並套用無 GPU 遠端桌面效能策略。
  - 智慧型 Swap 檢查（防卸載觸發 OOM）與 `vm.swappiness=20` 調校。
  - 虛擬音訊裝置（Dummy Audio Sink），相容 PulseAudio 與 PipeWire-Pulse，避免無音效卡 VPS 跑網頁影音異常。
  - 顯式 IPv4 綁定（完整相容停用 IPv6 的主機）、自動停用 VPS 無用硬體服務（且絕不當下中斷 `NetworkManager` 影響 SSH）、Polkit 彈窗修正與部署後自動自檢。

---

## 系統與環境說明

> 我們在環境測試時，僅做了 Ubuntu 的測試；若是其他作業系統，請自行確認是否能夠正常運行。

---

## 快速開始

### 1. 下載並啟動互動選單（推薦）

```bash
git clone https://github.com/sudo-brew-tea/DVC-Fast.git
cd DVC-Fast
sudo bash install.sh
```

互動選單將依序引導設定：
1. **部署模式**：原生模式 (`native`) / Docker 模式 (`docker`)
2. **圖形桌面 UI**：`Openbox` / `LXDE` / `XFCE4`
3. **遠端連線模式**：`xRDP` / `VNC` / `Web (瀏覽器)`
4. **網路與安全**：監聽位址（`0.0.0.0` 公網 / `127.0.0.1` SSH 通道）、自訂連接埠、Web 自簽 HTTPS、初始解析度
5. **帳號與密碼**：自訂非 root 帳號、自動產生隨機強密碼或手動隱藏輸入、最小權限 `sudo` 開關
6. **系統附屬元件**：智慧 Swap 大小、原生 `.deb` 繁中 Firefox、虛擬音訊裝置

### 2. 非互動指令列部署範例

```bash
# 範例 A：原生模式 + LXDE + xRDP + SSH 通道純本機安全模式（自動產生密碼）
sudo bash install.sh --non-interactive \
  --mode native --ui lxde --conn xrdp \
  --bind 127.0.0.1 --port 33899 --user dvcuser --auto-pass

# 範例 B：Docker 模式 + XFCE4 + 瀏覽器遠端桌面 (HTTPS) + 自訂埠 6443
printf '%s\n' 'MyStrong8' | sudo bash install.sh --non-interactive \
  --mode docker --ui xfce4 --conn web \
  --bind 0.0.0.0 --port 6443 --web-tls true --pass-stdin

# 範例 C：僅驗證環境與參數（不修改主機）
bash install.sh --non-interactive --dry-run \
  --mode native --ui openbox --conn vnc --port 59011 --auto-pass
```

完整參數請執行 `bash install.sh --help` 查看。

---

## 遠端連線方式

### 公網模式 (`0.0.0.0`)
請務必於雲端廠商後台（安全組 / 防火牆）放行你設定的 TCP 連接埠：
- **xRDP**：開啟 Windows「遠端桌面連線」或 macOS「Windows App」，輸入 `VPS_IP:連接埠`，Session 選 `Xorg`。
- **VNC**：使用 TigerVNC / RealVNC Viewer 連線 `VPS_IP:連接埠`。
- **Web**：瀏覽器開啟 `https://VPS_IP:連接埠/`（若使用自簽憑證，首次點擊「進階 → 繼續前往」即可）。

### 純本機安全模式 (`127.0.0.1`，最推薦)
不對外暴露任何遠端桌面埠，先在本機終端機建立 SSH 加密通道：

```bash
# 以 xRDP (埠 33899) 為例：
ssh -N -L 13389:127.0.0.1:33899 root@你的VPS_IP -p 22
```

接著本機客戶端直接連線 `127.0.0.1:13389` 即可（Web 模式則開啟 `http://127.0.0.1:16080/`）。

> **VNC / Web 密碼提示**：標準 VNC (`VncAuth`) 協定僅驗證密碼前 8 個字元，部署完成畫面與互動精靈皆會明確提醒。

---

## 日常維運工具 (`dvc-fast`)

安裝完成後會自動註冊全域指令 `dvc-fast`，執行 `sudo dvc-fast` 即可進入互動管理選單，或直接使用子指令：

| 指令 | 功能說明 |
| :--- | :--- |
| `sudo dvc-fast` | 開啟互動式維運管理選單 |
| `sudo dvc-fast status` | 查看部署模式、監聽埠、服務狀態、記憶體與連線資訊 |
| `sudo dvc-fast restart` | 重新啟動遠端桌面服務（相容 Native 與 Docker） |
| `sudo dvc-fast reset-session` | 強制重置卡死的桌面工作階段（解決黑畫面／凍結） |
| `sudo dvc-fast fix-firefox` | 強制結束卡死的 Firefox 並清除 `.parentlock` 鎖定檔 |
| `sudo dvc-fast passwd [--stdin]` | 修改登入密碼（同時同步 Linux / VNC / Docker 憑證） |
| `sudo dvc-fast port <埠> [IP]` | 即時切換連接埠或 `0.0.0.0` / `127.0.0.1` 並更新防火牆 |
| `sudo dvc-fast logs [行數]` | 檢視最近服務日誌 |
| `sudo dvc-fast reconfigure` | 重新啟動安裝精靈（切換 UI、協定或 Native/Docker 模式） |
| `sudo dvc-fast uninstall [--purge] [-y]` | 安全卸載 DVC-Fast（加 `--purge` 一併刪除資料目錄） |

---

## 專案目錄結構

```text
DVC-Fast/
├── install.sh                 # 主部署入口（互動選單 + CLI 參數 + --dry-run）
├── bin/
│   └── dvc-fast               # 全域維運管理 CLI 與互動選單
├── lib/
│   ├── common.sh              # 共用常數、OS 偵測、參數驗證、設定持久化
│   ├── tui.sh                 # 零依賴純終端機互動精靈
│   ├── swap.sh                # 智慧 Swap 管理（OOM 防護 + swappiness）
│   ├── user.sh                # 桌面帳號與最小權限管理
│   ├── browser.sh             # Mozilla 原生 .deb Firefox（封鎖 Snap）與策略調校
│   ├── audio.sh               # 無音效卡虛擬音訊 (Dummy Audio Sink)
│   ├── desktop.sh             # Openbox / LXDE / XFCE4 配置、Polkit 修正與去肥大
│   ├── conn_xrdp.sh           # xRDP 配置（awk 狀態機 + IPv4 顯式綁定）
│   ├── conn_vnc.sh            # TigerVNC 配置（跨版本 Xtigervnc 封裝）
│   ├── conn_web.sh            # noVNC + websockify + 自動自簽 HTTPS
│   ├── docker_mode.sh         # Docker Engine 安裝與 Compose 生命週期管理
│   ├── firewall.sh            # UFW / iptables 防火牆管理
│   ├── verify.sh              # 部署後自檢與連線資訊摘要
│   └── uninstall.sh           # 安全卸載模組
├── docker/
│   ├── Dockerfile             # 多變體桌面映像（3 種 UI × 3 種協定）
│   ├── entrypoint.sh          # 無 systemd 容器入口與進程監管
│   └── dvc-set-password.sh    # stdin 免明文憑證注入工具
├── scripts/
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
`DVC-Fast` 僅為自動化部署與設定工具，**本倉庫未內嵌、修改或重新分發任何第三方軟體的二進位檔或原始碼**。部署過程中，所有軟體皆由使用者主機直接自各自官方套件庫（如 Ubuntu、Debian、Mozilla、Docker）下載安裝，並各自受其上游授權協議規範，包含但不限於：

- **xRDP / xorgxrdp** — Apache License 2.0
- **TigerVNC** — GNU GPL v2.0
- **noVNC** — Mozilla Public License 2.0 (MPL-2.0)
- **websockify** — GNU LGPL v3.0
- **Openbox / LXDE / XFCE4** — GNU GPL v2.0（及各子元件授權）
- **Mozilla Firefox** — Mozilla Public License 2.0 (MPL-2.0)
- **PulseAudio / PipeWire** — GNU LGPL v2.1+ / MIT
- **Google Noto CJK Fonts** — SIL Open Font License 1.1 (OFL-1.1)
- **Docker Engine** — Apache License 2.0

*注意：若您自行使用 `docker/Dockerfile` 建置映像並將成品公開分發至映像倉庫（如 Docker Hub / GHCR），需自行遵循容器內所含各上游套件之授權規定。*

### 商標與免責聲明
Ubuntu、Debian、Mozilla Firefox、Docker 等名詞均為其各自擁有者之商標或註冊商標。本專案為獨立開源工具，與上述機構無任何從屬或官方背書關係；本軟體依 GPL-3.0 條款以「現狀（AS IS）」提供，不附帶任何明示或默示保證。
