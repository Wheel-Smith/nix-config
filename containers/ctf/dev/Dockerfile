# Slim Debian workstation for opencode, notes and git, plus small checks over
# the VPN (nmap/dig/curl/nc). Attack and analysis tooling (metasploit, john,
# hashcat, wordlists, gobuster, pefile...) lives on the Kali VM, not here.
FROM node:24-trixie-slim
ENV DEBIAN_FRONTEND=noninteractive

# No NET_RAW and no root at runtime (see README): nmap runs unprivileged and
# falls back to connect scans by itself, ping works through ping_group_range.
RUN apt-get update && apt-get install -y --no-install-recommends \
      bash ca-certificates curl git jq less nano openssh-client tmux \
      unzip zip file python3 procps rsync ripgrep \
      nmap bind9-dnsutils netcat-openbsd iproute2 iputils-ping \
    && rm -rf /var/lib/apt/lists/*

# opencode, configured for the gateway's key-injecting reverse proxy.
# OpenCode 2 is @opencode/cli (opencode-ai stopped at 1.x). Pinned: the lab
# can't self-update (no root, no registry egress) and a pin busts the layer
# cache, so bump it here to upgrade.
RUN npm install -g @opencode/cli@2.4.3 \
    && (cd /usr/local/lib/node_modules/@opencode/cli && node postinstall.mjs) \
    && rm /usr/local/bin/opencode \
    # npm pulls the musl build as well (~250 MB); this is glibc, bin/ uses the other.
    && rm -rf /usr/local/lib/node_modules/@opencode/cli/node_modules/@opencode/cli-linux-*-musl \
    && npm cache clean --force
# Wrapper: lets OpenCode's copy-on-select reach the Mac clipboard through tmux.
COPY --chmod=0755 opencode /usr/local/bin/opencode
COPY opencode.json /etc/ctf/opencode.json

# The node image's own user holds uid 1000; ctf needs it (matches the files
# in /work and the devhome volume).
RUN userdel -r node && useradd -m -u 1000 -s /bin/bash ctf
# System-wide, not ~/.tmux.conf: /home/ctf is a persistent volume, so a file
# baked into it would never pick up a rebuilt image.
COPY tmux.conf /etc/tmux.conf
COPY --chmod=0755 xsel /usr/local/bin/xsel
COPY apt-proxy.conf /etc/apt/apt.conf.d/99proxy

# Everything not on the tunnel goes through the gateway's approval proxy.
# Private ranges (the CTF network) bypass it and ride the VPN directly.
ENV OPENCODE_CONFIG=/etc/ctf/opencode.json \
    HTTP_PROXY=http://127.0.0.1:3128 HTTPS_PROXY=http://127.0.0.1:3128 \
    http_proxy=http://127.0.0.1:3128 https_proxy=http://127.0.0.1:3128 \
    NO_PROXY=localhost,127.0.0.1,10.0.0.0/8,172.16.0.0/12,192.168.0.0/16,.htb,.local \
    no_proxy=localhost,127.0.0.1,10.0.0.0/8,172.16.0.0/12,192.168.0.0/16,.htb,.local

USER ctf
WORKDIR /work
