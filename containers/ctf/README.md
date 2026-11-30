# CTF lab

Isolated slim Debian workstation on a VPN tunnel. Lives in `nix-config/containers/ctf`;
the host side (the `ctf` Colima VM) is `modules/home/ctf.nix`. Your files go in
`~/projects/ITC8075` (the course folder, mounted at `/work`).

```
 Mac ── Colima VM "ctf" (mounts only ~/projects/ITC8075)
          ├─ gateway  openconnect · nftables kill switch · DNS · egress proxy · key proxy
          └─ dev      Debian slim + opencode     (shares the gateway's network namespace)
 Mac ── host/approvald.py  macOS "allow this host?" dialog
```

## First time

```bash
cd containers/ctf
cp .env.example .env && $EDITOR .env     # VPN server, user, protocol
bin/ctf secrets                           # Keychain: VPN password, API keys
devpod up ctf                             # or: bin/ctf up
bin/ctf shell                             # tmux in the dev container; run `opencode`
```

## Day to day (DevPod)

The lab is a DevPod workspace like the other dev containers
(`modules/home/devpod.nix`):

```
devpod up ctf             start VM, approval daemon, gateway (VPN) and dev
devpod ssh ctf            plain shell (bin/ctf shell gives the tmux session)
devpod stop ctf           stop the lab (also stops the approval daemon)
devpod up ctf --recreate  after changing a Dockerfile or compose.yaml
```

`devpod` is a wrapper: for `ctf` it runs `bin/ctf devpod ...`, which reads the
Keychain secrets and resolves the VPN address into its own environment (never
a file) before handing over to DevPod. The compose project stays `ctf`, so the
`gwstate`/`devhome` volumes and the other `bin/ctf` commands are unchanged.

## What is enforced

- **Files:** the VM mounts only `~/projects/ITC8075`. Nothing else on the Mac is reachable.
- **Network:** gateway output policy is drop. Allowed: the tunnel (`tun0`), root
  to the VPN server only, and the proxy uid to the public internet. If the VPN
  drops, everything stays blocked (kill switch).
- **New hosts:** any non-tunnel destination goes through the proxy and pops a
  dialog on the Mac: Deny / Allow this session / Always allow (`bin/ctf allowed`).
  Web ports only (80, 443); anything else is refused without asking. Every host
  you allow is a way out for whatever runs in the lab, opencode included: deny
  what you did not ask for (an agent "testing the proxy" is not a reason).
- **DNS:** only `CTF_DNS_DOMAINS` resolve, via the VPN's DNS. No DNS tunnelling.
- **LLM keys:** live only in the gateway; opencode talks to
  `127.0.0.1:8080/{deepseek,openrouter}` with a dummy key.
- **dev:** non-root, all capabilities dropped except SETUID/SETGID (DevPod's
  agent enters as root and switches to `ctf`; processes running as `ctf` still
  have an empty capability set), `no-new-privileges`. DevPod is set to forward
  no SSH agent, keys, git or docker credentials, and injects its agent from the
  Mac, so the lab needs no extra egress for it.

## Devpod image

`dev/Dockerfile`, on `node:24-trixie-slim`. It used to be Kali (8.5 GB, ~1240
packages) and is now ~1 GB, about 180 packages, most of it OpenCode's own binary.
Day to day the lab is opencode plus markdown; the attack tooling was a fallback,
and the Kali VM already has all of it.

- **In the image:** opencode (pinned, `@opencode/cli`), bash, tmux, git, nano,
  less, jq, ripgrep, rsync, zip/unzip, file, python3 (no pip/venv), ssh client;
  for small checks over the VPN: nmap, dig, curl, nc, ip, ping.
- **On the Kali VM instead:** metasploit, john, hashcat, wordlists,
  gobuster/ffuf, impacket/nxc, static analysis (pefile, objdump, binwalk, 7z),
  sudo. Run them there and paste the output back.
- **VPN:** not part of this image. The gateway container runs openconnect and
  dev shares its network namespace, which is where `tun0` comes from.
- **No root:** no sudo, no capabilities, `no-new-privileges` (see above).
  nmap runs unprivileged and does connect scans by itself, no wrapper.
- **Adding a tool for now:** drop a static binary in `~/bin` (`/home/ctf` is a
  volume, so it survives a rebuild) or in `/work`. There is no apt (needs root)
  and no pip in the lab.
- **Adding a tool permanently:** add it to the apt line in `dev/Dockerfile`, then
  `devpod up ctf --recreate`.
- Checks after a rebuild: `opencode --version`, `ip -br addr` shows `tun0`,
  `ping`/`nmap -Pn -p22` reach the Kali VM, `touch /work/x && rm /work/x`, and
  selecting text in opencode inside tmux lands on the Mac clipboard.

## Known limits (read these)

- **Inside the tunnel is unrestricted** (reverse shells need inbound too). The
  agent can touch anything the VPN routes to: stay in scope.
- **Don't make `~/projects/ITC8075` a git repo:** the lab could plant `.git/hooks`
  that run on the Mac the next time you use git there.
- **`~/projects/ITC8075` is writable from the lab.** Treat its contents as untrusted; never
  run them on the Mac. That includes symlinks: the lab can plant one pointing at
  any Mac path, and a Mac tool that follows it (Finder preview, an editor, `cp -r`)
  reads the real file.
- **No NET_RAW** on dev, because AF_PACKET sockets bypass nftables. So: `nmap -sT`
  (not `-sS`), no scapy sniffing. ICMP ping works.
- The dev container's `NO_PROXY` sends private ranges around the proxy; extend
  it for unusual CTF address space.
- A spend-capped API key is still a key: cap it.
- **Don't run the lab VPN on the Mac at the same time** (`sudo openconnect cdel...`).
  It routes the VPN server's address into its own tunnel and gives the Mac the
  lab's split-horizon DNS, so the gateway can't connect and goes unhealthy.
  `ctf up` checks for this and offers to disconnect it.
