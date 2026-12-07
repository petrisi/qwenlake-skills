# Common LXD config keys

Set with `lxc config set NAME key=value` (instance), `lxc profile set PROFILE key=value`
(every instance using it), `lxc config set key=value` (server). `lxc config get`, and
`lxc config unset` back to the default. Full lists: `lxc config set --help` doesn't have them;
the LXD docs "Instance options" and "Server configuration" do.

## Instance

| Key | Values | Notes |
|---|---|---|
| `limits.cpu` | `2`, `0-3`, `1,3` | live. For containers this **pins** to that many CPUs (cpuset; measured: `limits.cpu=1` → one CPU, no time cap) |
| `limits.cpu.allowance` | `50%` or `50ms/100ms` | containers: `50%` is only a relative weight under contention (measured: cpu.weight 50, no cap); `50ms/100ms` is a hard cap of half a CPU (measured: cpu.max 50000 100000) |
| `limits.memory` | `1GiB`, `50%` | live for containers. Running VMs: growing past the boot-time size is refused, shrinking live can time out (both measured): set it, then `lxc restart` |
| `limits.processes` | `500` | containers |
| `boot.autostart` | `true`/`false`/unset | unset: restart if it was running when LXD stopped |
| `boot.autostart.delay`, `boot.autostart.priority` | seconds, number | start order |
| `boot.host_shutdown_timeout` | seconds | time to shut down cleanly before being killed |
| `security.nesting` | `true` | Docker/LXD inside a container |
| `security.privileged` | `true` | real root on the host: avoid |
| `security.secureboot` | `false` | VMs whose OS isn't signed for Secure Boot |
| `raw.idmap` | `both 1000 1000` | map one host uid/gid into a container |
| `cloud-init.user-data` | YAML text | first boot only; also `cloud-init.vendor-data`, `cloud-init.network-config` |
| `snapshots.schedule` | `@daily`, cron `0 3 * * *` | with `snapshots.expiry` (`14d`, `2w`) and `snapshots.pattern` (`auto-%d`) |
| `migration.stateful` | `true` | VMs: live migration and stateful snapshots |
| `volatile.*` | (read only) | LXD's own state: MAC addresses, idmap, last state; don't set |

Set several at once: `lxc config set web1 limits.cpu=2 limits.memory=2GiB`. Multi-line values
(cloud-init) from a file: `lxc config set web1 cloud-init.user-data - < user-data.yaml`.

## Devices (`lxc config device add NAME DEVICE TYPE key=value…`)

| Type | Keys | Example |
|---|---|---|
| `disk` (root) | `pool`, `size`, `path=/` | `lxc config device override web1 root size=20GiB` |
| `disk` (host folder) | `source`, `path`, `shift`, `readonly` | `source=/srv/data path=/data shift=true` |
| `disk` (custom volume) | `pool`, `source` (volume name), `path` | or `lxc storage volume attach` |
| `nic` | `nictype` (bridged, macvlan, routed, physical, sriov) or `network`, `parent`, `ipv4.address`, `hwaddr` | `override web1 eth0 ipv4.address=10.1.2.50` |
| `proxy` | `listen`, `connect`, `bind` (host/instance), `nat=true` | `listen=tcp:0.0.0.0:8080 connect=tcp:127.0.0.1:80` |
| `gpu` | `gputype` (physical, mdev, mig), `id`, `pci` | `lxc config device add web1 gpu gpu` |
| `usb` | `vendorid`, `productid` | from `lsusb` |
| `unix-char`, `unix-block` | `source`, `path` | `/dev/ttyUSB0` into a container |

`device override` changes a device that comes from a profile, for this instance only.

## Network (`lxc network set lxdbr0 key=value`)

| Key | Notes |
|---|---|
| `ipv4.address`, `ipv6.address` | `auto`, `none`, or `10.1.2.1/24` |
| `ipv4.nat` | `true` on managed bridges |
| `ipv4.dhcp.ranges` | `10.1.2.100-10.1.2.200` |
| `dns.domain` | default `lxd` |
| `ipv4.firewall` | `false`: LXD adds no firewall rules for this bridge (you manage them) |

## Storage (`lxc storage set POOL key=value`, `lxc storage volume set POOL VOLUME key=value`)

| Key | Notes |
|---|---|
| `size` | pool (loop-file pools only) or volume quota |
| `zfs.pool_name` | the ZFS pool behind the LXD pool |
| `volume.zfs.remove_snapshots` | allow restoring older snapshots (ZFS otherwise needs the newest) |
| `volume.snapshots.schedule` | default schedule for custom volumes |

## Server (`lxc config set key=value`)

| Key | Notes |
|---|---|
| `core.https_address` | `:8443` to accept remote clients (then `lxc config trust add --name CLIENT` makes a join token); `core.trust_password` no longer exists ("Unknown key") |
| `storage.backups_volume`, `storage.images_volume` | `POOL/VOLUME`: put exports and images on a volume |
| `images.auto_update_interval` | hours; `0` turns image auto-update off |
