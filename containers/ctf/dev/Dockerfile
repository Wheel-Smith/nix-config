FROM kalilinux/kali-rolling
ENV DEBIAN_FRONTEND=noninteractive

# Kali's top-10 plus the web/general tooling. No NET_RAW at runtime (see
# README): nmap uses connect scans (-sT), ping works through ping_group_range.
RUN apt-get update && apt-get install -y --no-install-recommends \
      kali-tools-top10 \
      python3 python3-pip python3-venv git tmux vim curl wget ca-certificates \
      iputils-ping iproute2 dnsutils netcat-openbsd socat ncat \
      ffuf gobuster mitmproxy sqlmap whatweb \
      nodejs npm build-essential python3-dev \
      python3-pwntools python3-unicorn python3-impacket python3-gmpy2 python3-pycryptodome \
      python3-requests python3-bs4 ipython3 \
      man-db manpages less file unzip zip 7zip nano jq tree xxd gdb whois \
      openssh-client smbclient ftp telnet iputils-tracepath \
      libimage-exiftool-perl binwalk hashcat pocl-opencl-icd nikto exploitdb \
      enum4linux evil-winrm feroxbuster wordlists \
    && rm -rf /var/lib/apt/lists/* \
    # Kali ships nmap (and a few others) with file capabilities. dev runs with
    # no capabilities and no-new-privileges, under which the kernel refuses to
    # exec such a file at all ("Operation not permitted"). Strip them: nmap then
    # runs unprivileged and falls back to connect scans by itself.
    && getcap -r / 2>/dev/null | awk '{print $1}' | xargs -r -n1 setcap -r

# Python for CTFs, in a venv (Kali enforces PEP 668).
# pwntools/unicorn/impacket come from Kali's apt (unicorn does not build from
# source on arm64); the venv sees them and holds the pip-only extras.
RUN python3 -m venv --system-site-packages /opt/venv \
    && /opt/venv/bin/pip install --no-cache-dir z3-solver

# opencode, configured for the gateway's key-injecting reverse proxy.
# OpenCode 2 is @opencode/cli (opencode-ai stopped at 1.x). Pinned: the lab
# can't self-update (no root, no registry egress) and a pin busts the layer
# cache, so bump it here to upgrade.
RUN npm install -g @opencode/cli@2.4.3 \
    && (cd /usr/local/lib/node_modules/@opencode/cli && node postinstall.mjs)
COPY opencode.json /etc/ctf/opencode.json

RUN useradd -m -u 1000 -s /bin/bash ctf
# System-wide, not ~/.tmux.conf: /home/ctf is a persistent volume, so a file
# baked into it would never pick up a rebuilt image.
COPY tmux.conf /etc/tmux.conf
COPY --chmod=0755 xsel /usr/local/bin/xsel
COPY apt-proxy.conf /etc/apt/apt.conf.d/99proxy

# Everything not on the tunnel goes through the gateway's approval proxy.
# Private ranges (the CTF network) bypass it and ride the VPN directly.
ENV PATH=/opt/venv/bin:$PATH \
    OPENCODE_CONFIG=/etc/ctf/opencode.json \
    HTTP_PROXY=http://127.0.0.1:3128 HTTPS_PROXY=http://127.0.0.1:3128 \
    http_proxy=http://127.0.0.1:3128 https_proxy=http://127.0.0.1:3128 \
    NO_PROXY=localhost,127.0.0.1,10.0.0.0/8,172.16.0.0/12,192.168.0.0/16,.htb,.local \
    no_proxy=localhost,127.0.0.1,10.0.0.0/8,172.16.0.0/12,192.168.0.0/16,.htb,.local

USER ctf
WORKDIR /work
