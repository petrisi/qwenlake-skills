# LXD troubleshooting

## Where to look

```sh
lxc info web1 --show-log | tail -20
lxc warning list
sudo journalctl -u snap.lxd.daemon -n 50 --no-pager
lxc operation list
```

- `lxc monitor --pretty --type=logging --loglevel=info` follows the daemon log live (Ctrl+C to
  stop); `--type=lifecycle` shows instance start/stop/create events.
- LXD's files are under `/var/snap/lxd/common/lxd/` (`logs/`, `database/`, `storage-pools/`),
  readable with sudo only. Instance logs: `logs/NAME/`.

## Instance won't start

| Message | Cause | Fix |
|---|---|---|
| `bind: address already in use` (proxy device) | another process or instance has that host port (a copy inherits the original's proxy) | `lxc config device remove NAME DEVICE` or change `listen` |
| `MAC address … already defined on another NIC` | copied config (`lxc copy --refresh`, a hand-written `hwaddr`) | `lxc config unset NAME volatile.eth0.hwaddr` on the copy, then start (LXD makes a new one); after a refresh also remove the proxy devices again |
| `Failed to mount … shift` / files show as `nobody` | no idmapped-mount support for that filesystem | newer kernel/ZFS, or `raw.idmap` for one user |
| `Instance is not running` on `lxc exec` | stopped | `lxc start NAME` |
| `LXD VM agent is not currently running` | a VM that is still booting (measured right after `lxc start`) | wait ~30 s; `lxc console NAME` shows the boot |
| VM: `Secure Boot` / no boot device | unsigned OS image | `lxc config set NAME security.secureboot=false` |
| `Not enough space` | pool full (ZFS keeps deleted images while clones exist) | `lxc storage info POOL`, delete old snapshots/images, grow the pool |
| `idmap … overlaps` | `raw.idmap` or `security.idmap.isolated` ranges | the snap maps container ids to host 1000000+ (1e9 ids) by default: `lxc config get NAME volatile.idmap.current`; with `/etc/subuid` and `/etc/subgid` root entries, those ranges are used instead |

## No network in an instance

1. `lxc list -c n4` empty for a container: no DHCP lease. `lxc network list-leases lxdbr0`;
   `lxc exec NAME -- ip a`; dnsmasq running (`ps -C dnsmasq`)?
2. Address but no internet, DNS fine: the host's FORWARD chain drops it. `sudo iptables -S
   FORWARD | head -1` → `-P FORWARD DROP` usually means **Docker** (SKILL.md section 5); also ufw
   (`sudo ufw status verbose`) and firewalld.
3. Nothing at all after a host change: `lxc network show lxdbr0`; another DHCP/DNS server bound
   to the bridge (`sudo ss -lunp | grep ':67 '`).
4. VMs: the in-guest interface is `enp5s0`, not `eth0`.

## Daemon problems

- `lxc` says `Error: LXD unix socket … not accessible: permission denied`: the user isn't in the
  `lxd` group (or hasn't logged in again since being added; `newgrp lxd` for this shell).
- Hangs at start after an upgrade: `sudo journalctl -u snap.lxd.daemon -f`; database
  migrations can take minutes on big installations. Don't kill it.
- `snap refresh` failed half-way: `snap changes`, `snap tasks N`; `sudo snap revert lxd` only
  within the same database schema.
- Lost database, intact pool: `sudo lxd recover`.
- Restart the daemon without touching instances: `sudo systemctl reload snap.lxd.daemon`
  (measured). `sudo snap restart lxd` restarts all instances as well.
