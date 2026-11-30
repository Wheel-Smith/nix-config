# CTF lab

Isolated Kali workstation on a VPN tunnel. Lives in `nix-config/containers/ctf`;
the host side (the `ctf` Colima VM) is `modules/home/ctf.nix`. Your files go in
`~/projects/ITC8075` (the course folder, mounted at `/work`).

```
 Mac ── Colima VM "ctf" (mounts only ~/projects/ITC8075)
          ├─ gateway  openconnect · nftables kill switch · DNS · egress proxy · key proxy
          └─ dev      Kali + python + opencode   (shares the gateway's network namespace)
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
- **DNS:** only `CTF_DNS_DOMAINS` resolve, via the VPN's DNS. No DNS tunnelling.
- **LLM keys:** live only in the gateway; opencode talks to
  `127.0.0.1:8080/{deepseek,openrouter}` with a dummy key.
- **dev:** non-root, all capabilities dropped except SETUID/SETGID (DevPod's
  agent enters as root and switches to `ctf`; processes running as `ctf` still
  have an empty capability set), `no-new-privileges`. DevPod is set to forward
  no SSH agent, keys, git or docker credentials, and injects its agent from the
  Mac, so the lab needs no extra egress for it.

## Known limits (read these)

- **Inside the tunnel is unrestricted** (reverse shells need inbound too). The
  agent can touch anything the VPN routes to: stay in scope.
- **Don't make `~/projects/ITC8075` a git repo:** the lab could plant `.git/hooks`
  that run on the Mac the next time you use git there.
- **`~/projects/ITC8075` is writable from the lab.** Treat its contents as untrusted; never
  run them on the Mac.
- **No NET_RAW** on dev, because AF_PACKET sockets bypass nftables. So: `nmap -sT`
  (not `-sS`), no scapy sniffing. ICMP ping works.
- The dev container's `NO_PROXY` sends private ranges around the proxy; extend
  it for unusual CTF address space.
- A spend-capped API key is still a key: cap it.
- **Don't run the lab VPN on the Mac at the same time** (`sudo openconnect cdel...`).
  It routes the VPN server's address into its own tunnel and gives the Mac the
  lab's split-horizon DNS, so the gateway can't connect and goes unhealthy.
  `ctf up` checks for this and offers to disconnect it.
