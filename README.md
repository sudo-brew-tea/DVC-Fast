# DVC-Fast

**Lightweight, selectable Linux GUI remote desktop installer and management tool.**

**English** | [繁體中文](README_ZH-TW.md) | [简体中文](README_ZH-CN.md)  
**Overview:** Native & Docker Modes · Openbox / LXDE / XFCE4 · xRDP / TigerVNC / Web (noVNC) · License: [GPL-3.0](LICENSE)

`DVC-Fast` provides a zero-dependency **interactive terminal menu** alongside full **CLI automation flags** to deploy a clean, low-footprint Linux desktop environment on VPS servers, paired with a built-in day-2 management CLI (`dvc-fast`).

---

## Project Notice & Maintenance Status

> [!IMPORTANT]
> * **Original Development Language**: This project (including source code comments, default UI strings, and development context) was originally developed based on **Traditional Chinese**. If English-speaking or other non-Chinese developers find it difficult to read comments or work with the codebase, please feel free to use AI tools for translation and assistance.
> * **About the Author & No-Maintenance Policy**: The author does not know English or software development, and all development work in this repository was **completed entirely by AI (such as Google AI models)**. Therefore, this project is **effectively unmaintained and will not receive updates**, and **cannot accept any issue changes, feature requests, or code reviews**. You may still try submitting an issue, but it will most likely receive no response. If you need any modifications, fixes, or further development, please **fork this repository directly** and handle it in your own fork.

---

## Key Features

- **Pure Terminal Interactive Menu**: Zero external TUI package dependencies—works over any SSH client, with full `--non-interactive` and `--dry-run` support for scripted deployment.
- **Three Tiered Desktop Environments**:
  - **Openbox (Minimal)**: ~120–180 MB idle RAM, pre-configured with a `tint2` taskbar, right-click launcher menu, `pcmanfm`, and `lxterminal`.
  - **LXDE (Lightweight, Recommended)**: ~200–300 MB idle RAM, built on minimal `lxde-core`.
  - **XFCE4 (Full)**: ~350–500 MB idle RAM, full desktop experience with headless-unfriendly screen lockers removed.
- **Three Remote Connection Protocols**:
  - **xRDP**: Connect natively with Windows Remote Desktop (`mstsc`) or macOS Windows App for the smoothest experience.
  - **VNC (TigerVNC)**: Cross-platform lightweight access using a version-independent `Xtigervnc` supervisor with dynamic window resizing.
  - **Web (Browser Remote Desktop)**: Localhost-only TigerVNC behind `noVNC` + `websockify`—connect directly from any browser with optional auto-generated self-signed HTTPS/TLS and automatic viewport resizing.
- **Full Native & Docker Mode Parity**:
  - **Native Mode**: Installs directly on the host OS for the lowest memory overhead.
  - **Docker Mode**: Uses the project's multi-variant `Dockerfile` and `docker compose` (`shm_size: 1gb` to prevent browser tab crashes, persistent home volume, and `stdin`-only credential injection with zero plaintext passwords in `.env` or `docker inspect`).
- **Practical VPS Hardening**:
  - Blocks Ubuntu Snap transition packages for Firefox and installs native `.deb` Mozilla Firefox with headless software-rendering policies.
  - OOM-safe Swap provisioning with `vm.swappiness=20`.
  - Virtual Dummy Audio Sink compatible with both PulseAudio and PipeWire-Pulse for soundcard-less VPS hosts.
  - Explicit IPv4 binding (compatible with IPv6-disabled hosts), Polkit color-manager popup suppression, bloat service cleanup (never stopping `NetworkManager` live over SSH), and post-deploy verification.

---

## Environment & Compatibility

> Environment testing was conducted only on Ubuntu. If you are using another operating system, please verify compatibility on your own.

---

## Quick Start

### 1. Clone and Launch Interactive Menu (Recommended)

```bash
git clone https://github.com/sudo-brew-tea/DVC-Fast.git
cd DVC-Fast
sudo bash install.sh
```

The interactive wizard walks through:
1. **Deployment Mode**: Native (`native`) or Docker (`docker`)
2. **Desktop UI**: `openbox` / `lxde` / `xfce4`
3. **Connection Mode**: `xrdp` / `vnc` / `web` (Browser noVNC)
4. **Network & Security**: Bind address (`0.0.0.0` public or `127.0.0.1` SSH tunnel), custom port, Web self-signed HTTPS, and initial VNC resolution
5. **Account & Credentials**: Non-root username, auto-generated or hidden password input, and minimal-privilege `sudo` toggle
6. **System Extras**: Smart Swap sizing, native `.deb` Firefox, and Dummy Audio sink

### 2. Non-Interactive CLI Examples

```bash
# Example A: Native + LXDE + xRDP bound to localhost (SSH tunnel mode, auto password)
sudo bash install.sh --non-interactive \
  --mode native --ui lxde --conn xrdp \
  --bind 127.0.0.1 --port 33899 --user dvcuser --auto-pass

# Example B: Docker + XFCE4 + Browser Remote Desktop (HTTPS) on port 6443
printf '%s\n' 'MyStrong8' | sudo bash install.sh --non-interactive \
  --mode docker --ui xfce4 --conn web \
  --bind 0.0.0.0 --port 6443 --web-tls true --pass-stdin

# Example C: Validate environment and parameters without making system changes
bash install.sh --non-interactive --dry-run \
  --mode native --ui openbox --conn vnc --port 59011 --auto-pass
```

Run `bash install.sh --help` for the complete list of CLI options.

---

## Connecting to Your Desktop

### Public Mode (`0.0.0.0`)
Make sure your cloud provider's security group / firewall allows inbound TCP traffic on your chosen port:
- **xRDP**: Open Windows Remote Desktop (`mstsc`) or macOS Windows App, connect to `VPS_IP:PORT`, and choose session `Xorg`.
- **VNC**: Connect with TigerVNC or RealVNC Viewer to `VPS_IP:PORT`.
- **Web**: Open `https://VPS_IP:PORT/` in your browser (for self-signed certificates, accept the browser warning on first visit).

### Localhost-Only Mode (`127.0.0.1`, Recommended)
Zero remote desktop ports are exposed publicly. First open an encrypted SSH tunnel from your local machine:

```bash
# Example for xRDP on port 33899:
ssh -N -L 13389:127.0.0.1:33899 root@<YOUR_VPS_IP> -p 22
```

Then connect your local client to `127.0.0.1:13389` (or open `http://127.0.0.1:16080/` for Web mode).

> **VNC / Web Password Note**: Standard VNC authentication (`VncAuth`) evaluates only the first 8 characters of the password.

---

## Day-2 Management (`dvc-fast`)

After installation, run `sudo dvc-fast` to open the interactive management menu, or invoke subcommands directly:

| Command | Description |
| :--- | :--- |
| `sudo dvc-fast` | Open the interactive day-2 management menu |
| `sudo dvc-fast status` | View deployment metadata, live service/container status, memory, and connection info |
| `sudo dvc-fast restart` | Restart remote desktop services (Native or Docker) |
| `sudo dvc-fast reset-session` | Force-reset a frozen user desktop session (fixes blank/hung screens) |
| `sudo dvc-fast fix-firefox` | Force-kill hung Firefox processes and remove stale `.parentlock` files |
| `sudo dvc-fast passwd [--stdin]` | Reset login password across Linux, VNC, and Docker credentials |
| `sudo dvc-fast port <PORT> [BIND]` | Change listening port or bind address (`0.0.0.0` / `127.0.0.1`) and update firewall rules |
| `sudo dvc-fast logs [N]` | Inspect recent service or container logs (default: 40 lines) |
| `sudo dvc-fast reconfigure` | Re-run the full setup wizard (switch UI, protocol, or Native/Docker mode) |
| `sudo dvc-fast uninstall [--purge] [-y]` | Safely uninstall DVC-Fast (`--purge` also removes persisted container data) |

---

## Project Structure

```text
DVC-Fast/
├── install.sh                 # Main installer (interactive wizard + CLI flags + --dry-run)
├── bin/
│   └── dvc-fast               # Global day-2 management CLI & interactive menu
├── lib/
│   ├── common.sh              # Shared constants, OS detection, validation, config persistence
│   ├── tui.sh                 # Zero-dependency pure terminal wizard
│   ├── swap.sh                # OOM-safe Swap provisioning & swappiness tuning
│   ├── user.sh                # Desktop user & minimal-privilege management
│   ├── browser.sh             # Native .deb Firefox installer (Snap-blocked) & policies
│   ├── audio.sh               # Headless virtual Dummy Audio sink (PulseAudio / PipeWire)
│   ├── desktop.sh             # Openbox / LXDE / XFCE4 setup, Polkit fixes, bloat cleanup
│   ├── conn_xrdp.sh           # xRDP configuration (INI state machine + explicit IPv4)
│   ├── conn_vnc.sh            # TigerVNC configuration (Xtigervnc wrapper + systemd)
│   ├── conn_web.sh            # noVNC + websockify + auto self-signed HTTPS
│   ├── docker_mode.sh         # Docker Engine setup & Compose lifecycle management
│   ├── firewall.sh            # UFW / iptables rule management
│   ├── verify.sh              # Post-deploy socket/service verification & summary
│   └── uninstall.sh           # Clean Native & Docker uninstaller
├── docker/
│   ├── Dockerfile             # Multi-variant container image (3 UIs x 3 protocols)
│   ├── entrypoint.sh          # systemd-free container entrypoint & process supervisor
│   └── dvc-set-password.sh    # Secret-free stdin credential injector
├── scripts/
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
`DVC-Fast` is an automation and configuration tool; **this repository does not bundle, modify, or redistribute third-party binaries or source code.** During deployment, packages are downloaded directly on the user's machine from their respective official upstream repositories (such as Ubuntu, Debian, Mozilla, and Docker). Each installed third-party component remains subject to its own upstream license, including but not limited to:

- **xRDP / xorgxrdp** — Apache License 2.0
- **TigerVNC** — GNU GPL v2.0
- **noVNC** — Mozilla Public License 2.0 (MPL-2.0)
- **websockify** — GNU LGPL v3.0
- **Openbox / LXDE / XFCE4** — GNU GPL v2.0 (and component licenses)
- **Mozilla Firefox** — Mozilla Public License 2.0 (MPL-2.0)
- **PulseAudio / PipeWire** — GNU LGPL v2.1+ / MIT
- **Google Noto CJK Fonts** — SIL Open Font License 1.1 (OFL-1.1)
- **Docker Engine** — Apache License 2.0

*Note: If you build and publicly redistribute pre-built Docker images generated from `docker/Dockerfile`, you are responsible for complying with the license terms of all upstream packages included inside those images.*

### Trademarks & Disclaimer
Ubuntu, Debian, Mozilla Firefox, Docker, and other referenced product names are trademarks or registered trademarks of their respective owners. `DVC-Fast` is an independent open-source project and is not affiliated with or endorsed by them. This software is provided **"AS IS"** under GPL-3.0 without warranty of any kind.
