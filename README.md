# DVC-Fast

**Lightweight, selectable Linux GUI remote desktop installer and SSH control panel.**

**English** | [繁體中文](README_ZH-TW.md) | [简体中文](README_ZH-CN.md)  
**Overview:** Standard (Native) & Docker (Multi-Instance) · Openbox / LXDE / XFCE4 · xRDP / TigerVNC / Web (noVNC + Caddy HTTPS) · License: [GPL-3.0](LICENSE)

`DVC-Fast` provides a zero-dependency **trilingual SSH control panel** (run `DVC-Fast` directly in SSH, similar to `3x-ui`) alongside full **CLI automation flags** to deploy and manage lightweight Linux desktop environments on VPS servers.

---

## Project Notice & Maintenance Status

> [!IMPORTANT]
> * **Original Development Language**: This project (including source code comments, default UI strings, and development context) was originally developed based on **Traditional Chinese**. If English-speaking or other non-Chinese developers find it difficult to read comments or work with the codebase, please feel free to use AI tools for translation and assistance.
> * **About the Author & No-Maintenance Policy**: The author does not know English or software development, and all development work in this repository was **completed entirely by AI (such as Google AI models)**. Therefore, this project is **effectively unmaintained and will not receive updates**, and **cannot accept any issue changes, feature requests, or code reviews**. You may still try submitting an issue, but it will most likely receive no response. If you need any modifications, fixes, or further development, please **fork this repository directly** and handle it in your own fork.

---

## Key Features

- **Unified Local SSH Control Panel (`DVC-Fast` / `dvc-fast`)**:
  - Type `sudo DVC-Fast` anytime over SSH to install, manage, switch hosts, modify settings, switch between Standard and Docker modes, clean data/cache, change language, update, or uninstall.
  - **Smart Mode Detection & Dynamic Filtering**: Automatically detects whether the host is in **Not Installed**, **Standard (Native)**, or **Docker (Multi-Instance)** mode and hides irrelevant options.
- **Trilingual Terminal UI (`1` English / `2` 繁體中文 / `3` 简体中文)**:
  - Instant language selection on first launch or anytime inside the panel (`Change Language`) and via `--lang en|zh-TW|zh-CN`.
- **Two Deployment Modes**:
  - **1. Standard Mode (Native)**: Direct host install with the lowest memory footprint (best for 1–2 GB VPS).
  - **2. Docker Mode (Multi-Instance)**: Run multiple isolated desktop containers on a single VPS—each with its own name, port (with cross-instance collision checks), persistent home directory, and optional HTTPS site.
- **Three Tiered Desktop Environments**:
  - **Openbox (Minimal)**: ~120–180 MB idle RAM, pre-configured with `tint2`, right-click launcher menu, `pcmanfm`, and `lxterminal`.
  - **LXDE (Lightweight, Recommended)**: ~200–300 MB idle RAM, based on `lxde-core`.
  - **XFCE4 (Full)**: ~350–500 MB idle RAM, with headless-unfriendly screen lockers removed.
- **Three Remote Connection Protocols + Full Web HTTPS Options**:
  - **xRDP**: Native Windows (`mstsc`) / macOS Windows App support.
  - **VNC (TigerVNC)**: Version-independent `Xtigervnc` supervisor with dynamic resizing.
  - **Web (Browser noVNC)** with **4 TLS modes**:
    1. **Self-Signed HTTPS** (instant on any IP/port)
    2. **Real Domain Auto HTTPS** (Caddy + free Let's Encrypt certificate)
    3. **Public IP Certificate** (Caddy + Let's Encrypt 6-day `shortlived` ACME profile, auto-renewed)
    4. **Plain HTTP** (for `127.0.0.1` SSH tunnel or external proxy)
- **One-Line Remote Install (No `git` Required) & Built-in Updater**:
  - Install directly via `curl` / `wget` + `tar`, and update program files cleanly via `sudo DVC-Fast update` without touching configs or user data.
- **Practical VPS Hardening**:
  - Blocks Ubuntu Snap Firefox transition packages, installs Mozilla native `.deb` Firefox with software-rendering policies, OOM-safe Swap + `vm.swappiness=20`, flock-guarded Dummy Audio sink (PulseAudio / PipeWire-Pulse compatible), explicit IPv4 binding, Polkit popup fixes, and bloat service cleanup (never stopping `NetworkManager` live over SSH).

---

## Environment & Compatibility

> Environment testing was conducted only on Ubuntu. If you are using another operating system, please verify compatibility on your own.

---

## Quick Start

### Option 1: One-Line Remote Install (No `git` Required — Recommended)

```bash
curl -fsSL https://raw.githubusercontent.com/sudo-brew-tea/DVC-Fast/main/scripts/bootstrap.sh | sudo bash
```

Or install a specific release tag (as root):

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/sudo-brew-tea/DVC-Fast/main/scripts/bootstrap.sh) v1.1.0
```

Once installed, open the SSH Control Panel anytime by running:

```bash
sudo DVC-Fast
```

### Option 2: Clone Locally

```bash
git clone https://github.com/sudo-brew-tea/DVC-Fast.git
cd DVC-Fast
sudo bash install.sh
```

### Option 3: Non-Interactive CLI Examples

```bash
# Example A: Standard (Native) + LXDE + xRDP on localhost (SSH tunnel)
sudo bash install.sh --non-interactive --lang en \
  --mode native --ui lxde --conn xrdp \
  --bind 127.0.0.1 --port 33899 --user dvcuser --auto-pass

# Example B: Docker Multi-Instance + XFCE4 + Web Real Domain Auto HTTPS (Caddy)
printf '%s\n' 'MyStrong8' | sudo bash install.sh --non-interactive --lang en \
  --mode docker --instance desk1 --ui xfce4 --conn web \
  --web-tls-mode domain --web-domain desk.example.com --port 443 --pass-stdin

# Example C: Docker Multi-Instance + Openbox + Web Public IP Certificate (Caddy ACME)
sudo bash install.sh --non-interactive --lang en \
  --mode docker --instance desk2 --ui openbox --conn web \
  --web-tls-mode ip-cert --web-domain 203.0.113.10 --port 6443 --auto-pass
```

Run `bash install.sh --help` for all supported flags.

---

## Connecting to Your Desktop

### Public Mode (`0.0.0.0`)
Ensure your cloud firewall / security group allows TCP traffic on your selected port (and **TCP 80** when using Caddy Domain or Public IP ACME certificates):
- **xRDP**: Connect via Windows Remote Desktop (`mstsc`) or macOS Windows App to `VPS_IP:PORT` (Session: `Xorg`).
- **VNC**: Connect with TigerVNC / RealVNC Viewer to `VPS_IP:PORT`.
- **Web**: Open `https://<DOMAIN_OR_IP>/` (port `443`) or `https://<DOMAIN_OR_IP>:<PORT>/`.

### Localhost-Only Mode (`127.0.0.1`, Recommended)
Zero remote desktop ports are exposed publicly. Open an encrypted SSH tunnel from your local machine first:

```bash
ssh -N -L 13389:127.0.0.1:33899 root@<YOUR_VPS_IP> -p 22
```

Then connect locally to `127.0.0.1:13389` (or `http://127.0.0.1:16080/` for Web mode).

> **VNC / Web Password Note**: Standard VNC authentication (`VncAuth`) evaluates only the first 8 characters of the password.

---

## SSH Control Panel & CLI (`DVC-Fast`)

Run `sudo DVC-Fast` (or `sudo dvc-fast`) to open the interactive control panel, or call subcommands directly:

| Command | Description |
| :--- | :--- |
| `sudo DVC-Fast` | Open the mode-aware interactive SSH control panel |
| `sudo DVC-Fast install` | Run deployment wizard / create a new host |
| `sudo DVC-Fast list` | List all Docker instances with live status, UI, protocol, and ports |
| `sudo DVC-Fast use <name>` | Switch the active Docker instance |
| `sudo DVC-Fast status [name]` | Show detailed status, memory, and connection details |
| `sudo DVC-Fast start\|stop\|restart [name]` | Control host services or containers |
| `sudo DVC-Fast reset-session [name]` | Force-reset a frozen desktop session |
| `sudo DVC-Fast fix-firefox [name]` | Kill hung Firefox processes and remove `.parentlock` files |
| `sudo DVC-Fast passwd [--stdin] [name]` | Change desktop login password |
| `sudo DVC-Fast port [PORT] [BIND] [name]` | Modify port, bind address, or Web HTTPS certificate mode |
| `sudo DVC-Fast logs [N] [name]` | View recent service, container, and Caddy logs |
| `sudo DVC-Fast delete <name> [--purge]` | Delete a single Docker instance |
| `sudo DVC-Fast update [tag\|main]` | Check and update DVC-Fast from GitHub (no `git` required) |
| `sudo DVC-Fast lang [en\|zh-TW\|zh-CN]` | Switch terminal interface language |
| `sudo DVC-Fast uninstall [--purge] [-y]` | Uninstall DVC-Fast cleanly |

---

## Project Structure

```text
DVC-Fast/
├── install.sh                 # Core installer (wizard + CLI flags + --dry-run)
├── bin/
│   └── dvc-fast               # Unified SSH Control Panel & CLI (linked as DVC-Fast & dvc-fast)
├── lib/
│   ├── common.sh              # Constants, OS detection, validation, global/native config
│   ├── i18n.sh                # Trilingual engine (1=en, 2=zh-TW, 3=zh-CN)
│   ├── caddy.sh               # Caddy APT setup & modular Domain / Public IP ACME HTTPS
│   ├── instances.sh           # Docker multi-instance registry, migration & mode auto-detection
│   ├── tui.sh                 # Pure terminal interactive wizard
│   ├── swap.sh                # OOM-safe Swap provisioning & swappiness tuning
│   ├── user.sh                # Desktop user & minimal-privilege management
│   ├── browser.sh             # Native .deb Firefox installer (Snap-blocked) & policies
│   ├── audio.sh               # Flock-guarded headless Dummy Audio sink
│   ├── desktop.sh             # Openbox / LXDE / XFCE4 setup, Polkit fixes, bloat cleanup
│   ├── conn_xrdp.sh           # xRDP configuration (INI state machine + explicit IPv4)
│   ├── conn_vnc.sh            # TigerVNC configuration (Xtigervnc wrapper + Restart=always)
│   ├── conn_web.sh            # noVNC + websockify + Caddy HTTPS integration
│   ├── docker_mode.sh         # Docker Engine setup & multi-instance Compose lifecycle
│   ├── firewall.sh            # UFW / iptables rule management (incl. ACME port 80)
│   ├── verify.sh              # Post-deploy socket/service/Caddy verification & summary
│   ├── uninstall.sh           # Multi-instance & Native safe uninstaller
│   └── updater.sh             # GitHub tarball self-updater (no git required)
├── docker/
│   ├── Dockerfile             # Multi-variant container image (3 UIs x 3 protocols)
│   ├── entrypoint.sh          # systemd-free container entrypoint & process supervisor
│   └── dvc-set-password.sh    # Secret-free stdin credential injector
├── scripts/
│   ├── bootstrap.sh           # One-line curl/wget remote installer (no git required)
│   └── lint.sh                # LF, Bash syntax, anti-pattern, and ShellCheck linter
└── .github/workflows/ci.yml   # GitHub Actions CI verification pipeline
```

---

## Origin & Name Meaning

**D** — Discord · **VC** — Voice Chat · **Fast** — Fast Deployment

This project originated roughly **7,000 hours** before its `v1.0.0` release, born out of an early experiment to keep long-running cloud browser sessions active for Discord voice-chat hours. Running full Windows cloud servers turned out to be far too expensive, whereas a tuned lightweight Linux GUI environment (starting from a single-shot command snippet with a 5 GB swap file) made it possible to achieve the same workflow smoothly on an entry-level **USD 5–6/month** Linux VPS.

Over time, that rough one-off command evolved into reusable shell scripts, and eventually into this automated open-source project. Today, `DVC-Fast` is intentionally designed as a **clean, general-purpose lightweight Linux remote desktop deployment and management tool**—it contains **no automated login, bot, or unattended voice-joining scripts**, and all browser or desktop actions are performed manually by the user.

> [!WARNING]
> **Reliability Notice for Long-Running Voice-Chat Usage**: If you actually plan to use this project for long-running cloud voice sessions, be prepared in advance: you should run **at least two servers in different regions from different providers**. Based on our real-world testing, even the world's top three cloud providers (**GCP**, **AWS**, and **Microsoft Azure**) can experience disconnections within a few hundred hours and typically encounter stability issues roughly every **2,000 hours** (not counting provider maintenance windows). A single server is not enough—two or more is the practical minimum. Less reliable budget providers can suffer outages every few hundred to a few thousand hours.
>
> **Disclaimer**: If you choose to use it for this purpose, please review and follow the official [Discord Safety Center](https://discord.com/safety) and [Discord Terms of Service](https://discord.com/terms) on your own.

---

## License & Third-Party Notices

### Project License
Licensed under the **GNU General Public License v3.0 (GPL-3.0)**. See [LICENSE](LICENSE) for full terms.

### Third-Party Components
`DVC-Fast` is an automation and configuration tool; **this repository does not bundle, modify, or redistribute third-party binaries or source code.** During deployment, packages are downloaded directly on the user's machine from their respective official upstream repositories (such as Ubuntu, Debian, Mozilla, Caddy, and Docker). Each installed third-party component remains subject to its own upstream license, including but not limited to:

- **xRDP / xorgxrdp** — Apache License 2.0
- **TigerVNC** — GNU GPL v2.0
- **noVNC** — Mozilla Public License 2.0 (MPL-2.0)
- **websockify** — GNU LGPL v3.0
- **Caddy** — Apache License 2.0
- **Openbox / LXDE / XFCE4** — GNU GPL v2.0 (and component licenses)
- **Mozilla Firefox** — Mozilla Public License 2.0 (MPL-2.0)
- **PulseAudio / PipeWire** — GNU LGPL v2.1+ / MIT
- **Google Noto CJK Fonts** — SIL Open Font License 1.1 (OFL-1.1)
- **Docker Engine** — Apache License 2.0

*Note: If you build and publicly redistribute pre-built Docker images generated from `docker/Dockerfile`, you are responsible for complying with the license terms of all upstream packages included inside those images.*

### Trademarks & Disclaimer
Ubuntu, Debian, Mozilla Firefox, Caddy, Docker, and other referenced product names are trademarks or registered trademarks of their respective owners. `DVC-Fast` is an independent open-source project and is not affiliated with or endorsed by them. This software is provided **"AS IS"** under GPL-3.0 without warranty of any kind.
