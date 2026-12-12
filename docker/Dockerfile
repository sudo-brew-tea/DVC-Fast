# ==============================================================================
# DVC-Fast Multi-Variant Dockerfile
# Supports Ubuntu / Debian APT base images,
# UIs: openbox | lxde | xfce4
# Connection Modes: xrdp | vnc | web
# ==============================================================================

ARG BASE_IMAGE=ubuntu:22.04
FROM ${BASE_IMAGE}

ARG DESKTOP_UI=lxde
ARG CONN_MODE=xrdp
ARG INSTALL_FIREFOX=true
ARG ENABLE_DUMMY_AUDIO=true
ARG RDP_USER=dvcuser
ARG GRANT_SUDO=false

ENV DEBIAN_FRONTEND=noninteractive \
    NEEDRESTART_MODE=l \
    DVC_DESKTOP_UI="${DESKTOP_UI}" \
    DVC_CONN_MODE="${CONN_MODE}" \
    DVC_INSTALL_FIREFOX="${INSTALL_FIREFOX}" \
    DVC_ENABLE_DUMMY_AUDIO="${ENABLE_DUMMY_AUDIO}" \
    DVC_USER="${RDP_USER}" \
    DVC_VNC_RES="1280x720" \
    DVC_WEB_TLS="false"

# 1. Core utilities and desktop base dependencies
RUN apt-get update -y && \
    apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        wget \
        gnupg \
        dbus \
        dbus-x11 \
        x11-xserver-utils \
        fonts-noto-cjk \
        openssl \
        procps \
        sudo \
        locales && \
    if [ "${GRANT_SUDO}" = "true" ]; then \
        useradd -m -s /bin/bash -G sudo "${RDP_USER}"; \
    else \
        useradd -m -s /bin/bash "${RDP_USER}"; \
    fi && \
    rm -rf /var/lib/apt/lists/*

# 2. Block Ubuntu Snap Firefox transition package when base image is Ubuntu
RUN . /etc/os-release && \
    if [ "${ID}" = "ubuntu" ]; then \
        mkdir -p /etc/apt/preferences.d && \
        printf 'Package: firefox*\nPin: release o=Ubuntu\nPin-Priority: -1\n' \
            > /etc/apt/preferences.d/dvc-block-snap-firefox; \
    fi

# 3. Install selected Desktop UI (openbox | lxde | xfce4)
RUN apt-get update -y && \
    case "${DESKTOP_UI}" in \
        openbox) \
            apt-get install -y openbox tint2 pcmanfm lxterminal adwaita-icon-theme ;; \
        lxde) \
            apt-get install -y lxde-core lxterminal ;; \
        xfce4) \
            apt-get install -y xfce4 xfce4-terminal && \
            (apt-get remove -y light-locker xfce4-screensaver || true) ;; \
        *) \
            echo "Unsupported DESKTOP_UI: ${DESKTOP_UI}" >&2; exit 1 ;; \
    esac && \
    rm -rf /var/lib/apt/lists/*

# 4. Install native .deb Firefox (Mozilla official APT repo with ESR fallback on non-Ubuntu)
RUN if [ "${INSTALL_FIREFOX}" = "true" ]; then \
        . /etc/os-release && \
        mozilla_ok="false" && \
        install -d -m 0755 /etc/apt/keyrings && \
        if wget -q --timeout=20 https://packages.mozilla.org/apt/repo-signing-key.gpg \
            -O /etc/apt/keyrings/packages.mozilla.org.asc; then \
            chmod 644 /etc/apt/keyrings/packages.mozilla.org.asc && \
            printf 'deb [signed-by=/etc/apt/keyrings/packages.mozilla.org.asc] https://packages.mozilla.org/apt mozilla main\n' \
                > /etc/apt/sources.list.d/mozilla.list && \
            printf 'Package: *\nPin: origin packages.mozilla.org\nPin-Priority: 1000\n' \
                > /etc/apt/preferences.d/mozilla && \
            if apt-get update -y && apt-get install -y firefox firefox-l10n-zh-tw; then \
                mozilla_ok="true"; \
            fi; \
        fi && \
        if [ "${mozilla_ok}" != "true" ]; then \
            if [ "${ID}" != "ubuntu" ]; then \
                rm -f /etc/apt/sources.list.d/mozilla.list /etc/apt/preferences.d/mozilla && \
                apt-get update -y && \
                apt-get install -y firefox-esr firefox-esr-l10n-zh-tw; \
            else \
                echo "Failed to install native Firefox" >&2; exit 1; \
            fi; \
        fi && \
        install -d -m 0755 /etc/firefox/policies && \
        printf '{\n  "policies": {\n    "DisableTelemetry": true,\n    "DisableFirefoxStudies": true,\n    "DisablePocket": true,\n    "DontCheckDefaultBrowser": true,\n    "HardwareAcceleration": false,\n    "OverrideFirstRunPage": "",\n    "OverridePostUpdatePage": "",\n    "Preferences": {\n      "browser.tabs.unloadOnLowMemory": {"Value": false, "Status": "default"},\n      "layers.acceleration.disabled": {"Value": true, "Status": "default"},\n      "gfx.webrender.software": {"Value": true, "Status": "default"}\n    }\n  }\n}\n' \
            > /etc/firefox/policies/policies.json && \
        rm -rf /var/lib/apt/lists/*; \
    fi

# 5. Optional virtual audio (Dummy Audio Sink)
RUN if [ "${ENABLE_DUMMY_AUDIO}" = "true" ]; then \
        apt-get update -y && \
        if dpkg -s pipewire-pulse >/dev/null 2>&1; then \
            apt-get install -y pulseaudio-utils; \
        else \
            apt-get install -y pulseaudio pulseaudio-utils; \
        fi && \
        rm -rf /var/lib/apt/lists/*; \
    fi

# 6. Install selected connection protocol (xrdp | vnc | web)
RUN apt-get update -y && \
    case "${CONN_MODE}" in \
        xrdp) \
            apt-get install -y xrdp xorgxrdp && \
            if getent group ssl-cert >/dev/null 2>&1; then usermod -aG ssl-cert xrdp; fi && \
            awk 'BEGIN{g=0;d=0} /^\[.*\]/{if(g&&!d){print "port=tcp://:3389";d=1} g=($0=="[Globals]");print;next} g&&/^port=/&&!d{print "port=tcp://:3389";d=1;next} {print} END{if(g&&!d)print "port=tcp://:3389"}' \
                /etc/xrdp/xrdp.ini > /etc/xrdp/xrdp.ini.tmp && mv /etc/xrdp/xrdp.ini.tmp /etc/xrdp/xrdp.ini && \
            if [ -f /etc/xrdp/sesman.ini ]; then \
                awk 'BEGIN{g=0;d=0} /^\[.*\]/{if(g&&!d){print "ListenAddress=127.0.0.1";d=1} g=($0=="[Globals]");print;next} g&&/^ListenAddress=/&&!d{print "ListenAddress=127.0.0.1";d=1;next} {print} END{if(g&&!d)print "ListenAddress=127.0.0.1"}' \
                    /etc/xrdp/sesman.ini > /etc/xrdp/sesman.ini.tmp && mv /etc/xrdp/sesman.ini.tmp /etc/xrdp/sesman.ini; \
            fi ;; \
        vnc) \
            apt-get install -y tigervnc-standalone-server tigervnc-common ;; \
        web) \
            apt-get install -y tigervnc-standalone-server tigervnc-common novnc websockify && \
            install -d -m 0755 /opt/dvc-fast/novnc-web && \
            for item in /usr/share/novnc/*; do \
                if [ -e "${item}" ]; then \
                    ln -s "${item}" "/opt/dvc-fast/novnc-web/$(basename "${item}")"; \
                fi; \
            done && \
            rm -f /opt/dvc-fast/novnc-web/index.html && \
            printf '<!DOCTYPE html><html lang="zh-Hant"><head><meta charset="utf-8"><meta http-equiv="refresh" content="0; url=vnc.html?autoconnect=true&amp;resize=remote&amp;reconnect=true&amp;reconnect_delay=2000"><title>DVC-Fast Web Desktop</title></head><body style="background:#14171d;color:#eceff4;font-family:sans-serif;padding:2rem;"><p>正在連線至 DVC-Fast 瀏覽器桌面... <a style="color:#60a5fa;" href="vnc.html?autoconnect=true&amp;resize=remote&amp;reconnect=true&amp;reconnect_delay=2000">點此進入</a></p></body></html>\n' \
                > /opt/dvc-fast/novnc-web/index.html ;; \
        *) \
            echo "Unsupported CONN_MODE: ${CONN_MODE}" >&2; exit 1 ;; \
    esac && \
    rm -rf /var/lib/apt/lists/*

# 7. Install runtime helpers and entrypoint
COPY docker/entrypoint.sh /usr/local/bin/dvc-entrypoint.sh
COPY docker/dvc-set-password.sh /usr/local/bin/dvc-set-password.sh
RUN chmod 755 /usr/local/bin/dvc-entrypoint.sh /usr/local/bin/dvc-set-password.sh && \
    install -d -m 0755 /opt/dvc-fast/libexec /var/lib/dvc-fast

EXPOSE 3389 5901 6080

ENTRYPOINT ["/usr/local/bin/dvc-entrypoint.sh"]
