---
name: lxd
description: Run and operate LXD (Canonical's system container and VM manager, the `lxc` command) - launching containers and virtual machines, images and remotes (ubuntu:, images:), profiles and config keys (limits, autostart, cloud-init, nesting), devices (host folders with shift, proxy port forwards, NICs, GPU), the managed bridge and DNS, Docker on the same host breaking instance networking, storage pools and volumes (ZFS first, also dir, btrfs, LVM, Ceph), snapshots and schedules, export/import and backups, copying and moving instances between hosts, snap channels and upgrades (5.21 and 6 LTS), lxd recover, clustering, and differences to Incus. Not for Docker/Podman application containers, the old LXC tools (lxc-start, lxc-attach), or KVM/libvirt without LXD.
compatibility: LXD 5.21 LTS and 6 LTS (6.10.3 tested) from the snap; ZFS 2.x. Single host first; clustering in references/clustering.md.
metadata:
  platforms: linux
  requires-bins: lxc|lxd|snap
  verified-linux: "2026-12-07"
  tags: lxd, lxc, lxc launch, lxc exec, system container, linux container, virtual machine, lxd vm, lxd init, preseed, profile, lxd profile, image, remote, ubuntu image, images remote, cloud-init, limits.cpu, limits.memory, security.nesting, security.privileged, boot.autostart, device, disk device, shift, idmap, proxy device, port forward, nic, macvlan, bridge, lxdbr0, dnsmasq, docker breaks lxd, forward drop, storage pool, zfs, zpool, btrfs, lvm, ceph, custom volume, snapshot, snapshots.schedule, export, import, backup, restore, lxc copy, lxc move, migration, snap refresh, lxd upgrade, lxd 5.21, lxd 6, lts, lxd recover, cluster, clustering, evacuate, ovn, incus
  sources: "LXD 6.10 documentation (instances, devices, storage drivers, networks, backups, clustering, snap channels), LXD 6.10.0 LTS release notes, Canonical discourse (image server changes), Docker 29 packet filtering docs; every block tested 2026-12-07 with LXD 6.10.3 LTS on Ubuntu 26.04 in nested KVM test VMs (ZFS 2.4.1, Docker 29.1.3)"
---

# LXD

## 1. Orient before changing anything

```sh
lxc version
snap list lxd
lxc list -c ns4t
lxc storage list
lxc project list
```

- **LXD or Incus?** Incus is a 2023 community fork with its own command (`incus`). The two are
  close but have drifted apart (image servers, config keys, features): don't mix their
  documentation. Section 9.
- **`lxc` here is LXD's client**, not the old LXC tools (`lxc-start`, `lxc-attach`, `lxc-ls`),
  which are a different project.
- The snap channel says which series you are on: `6/stable` (6 LTS, 6.10+), `5.21/stable`
  (5.21 LTS), `latest/stable` (follows every feature release; avoid on servers).
- Before editing an instance, read its **expanded** config: profiles add devices and keys that
  `lxc config show NAME` alone doesn't list.

```sh
lxc config show web1 --expanded
lxc profile show default
```

## 2. Safety rules

- **The `lxd` group is root on the host**: anyone in it can mount the host's disk into a
  privileged container. Don't add users casually.
- **Snapshot before risky changes** (`lxc snapshot NAME before-upgrade`) and say how to go back
  (`lxc restore NAME before-upgrade`).
- Irreversible: `lxc delete --force`, `lxc storage delete`, `lxc storage volume delete`,
  `lxc network delete`, `lxc cluster remove`, `lxc project delete`, and `lxd sql` writes.
  Confirm with the user first; list what will be lost.
- `security.privileged=true` gives the container real root on the host. Prefer `shift=true` on
  disk devices, or `raw.idmap` for one user, to fix permission problems.

## 3. Instances

```sh
lxc launch ubuntu:26.04 web1
lxc launch ubuntu:26.04 vm1 --vm -c limits.cpu=2 -c limits.memory=4GiB
lxc exec web1 -- cloud-init status --wait
lxc exec web1 -- apt-get install -y nginx
lxc file push ./site.conf web1/etc/nginx/sites-available/site.conf
lxc config set web1 boot.autostart=true limits.cpu=2 limits.memory=1GiB
lxc list -c ns4t
```

- **Image remotes** (LXD 6.10): `ubuntu:` (Ubuntu cloud images), `ubuntu-minimal:`, and
  `images:` which now points to **images.lxd.canonical.com** (Debian, Alpine, Fedora, Rocky,
  Arch, … built by Canonical). The old community server `images.linuxcontainers.org` stopped
  serving LXD in 2024: guides that say otherwise are out of date. Names: `images:debian/13`,
  `images:alpine/3.22`; search with `lxc image list images: debian amd64 -c lfd`.
- **Containers** share the host kernel (fast, light). **VMs** (`--vm`) get their own kernel; their
  IP address and `lxc exec` work once the in-guest `lxd-agent` has started (about 30 s after boot):
  an empty IPv4 column just after launch is normal.
- Limits apply live to running instances (`limits.cpu`, `limits.memory`); disk size via the root
  device: `lxc config device override web1 root size=20GiB`.
- **cloud-init**: `cloud-init.user-data` (and `cloud-init.vendor-data`) in config or a profile;
  it runs once, on first boot. `user.user-data` is the older name.
- `boot.autostart`: unset means "restart if it was running when LXD stopped". Set it `true` or
  `false` to be explicit; `boot.autostart.delay` and `.priority` order the start.
- Containers running Docker or other containers inside need `security.nesting=true`.

## 4. Devices

```sh
lxc config device add web1 data disk source=/srv/data path=/data shift=true
lxc config device add web1 http proxy listen=tcp:0.0.0.0:8080 connect=tcp:127.0.0.1:80
lxc config device show web1
```

- **Host folders**: `shift=true` maps ownership so the unprivileged container sees the files with
  their host owners (measured: root-owned host files appear as root inside). Without it, files
  show as `nobody:nogroup` and writes fail. Needs idmapped mounts (kernel 5.12+, ZFS 2.2+).
  `readonly=true` for read-only.
- **Proxy devices** forward a host port into the instance: `listen` is on the host, `connect` is
  inside the instance. For many ports or VMs, a network forward (section 5) is better.
- **NICs**: `nictype=bridged parent=lxdbr0` (default profile), `nictype=macvlan parent=enp3s0`
  (instance appears on the LAN; **the host itself can't reach macvlan instances**, a kernel
  property: use a bridge if the host must reach them), `nictype=routed` (fixed public IPs).
  A static address on the managed bridge: `lxc config device override web1 eth0 ipv4.address=10.x.y.50`.
- GPU into a container: `lxc config device add NAME gpu gpu` (then the user-space driver inside
  must match the host's); USB: `usb vendorid=… productid=…`.

## 5. Networks

```sh
lxc network list
lxc network show lxdbr0
lxc network list-leases lxdbr0
```

- `lxdbr0` is a managed bridge with NAT, DHCP and DNS (dnsmasq). Instances resolve each other as
  `NAME.lxd`; to let the host resolve them too, point systemd-resolved at the bridge:
  `resolvectl dns lxdbr0 BRIDGE_IP; resolvectl domain lxdbr0 '~lxd'` (not persistent; a systemd
  unit or networkd config makes it so).
- **Docker on the same host can cut instances off.** If Docker starts before LXD enables IP
  forwarding (typically after a reboot), it sets the firewall's FORWARD policy to DROP and
  instances lose outbound traffic, while DNS still works (dnsmasq is on the host). Measured with
  Docker 29.1.3: fine right after installing Docker, broken after the next reboot.

```sh
sudo iptables -S FORWARD | head -1
```

  `-P FORWARD DROP` means it happened. Fixes (ask the user; both change the host firewall):
  - Enable IP forwarding at boot, before Docker starts; Docker 28+ then leaves the policy alone
    (measured: ACCEPT after reboot, instances online). This also lets the host route between all
    its interfaces, as before Docker:
    `echo 'net.ipv4.ip_forward=1' | sudo tee /etc/sysctl.d/60-ip-forward.conf`, then reboot.
  - Or allow just the bridge in Docker's user chain (works at once; not persistent by itself):
    `sudo iptables -I DOCKER-USER -i lxdbr0 -j ACCEPT` and
    `sudo iptables -I DOCKER-USER -o lxdbr0 -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT`.
- ufw on the host: allow the bridge (`sudo ufw allow in on lxdbr0`, `sudo ufw route allow in on
  lxdbr0`, `sudo ufw route allow out on lxdbr0`), or DHCP and DNS for instances fail.
- **Network forwards** expose instance ports on a host address without proxy devices:
  `lxc network forward create lxdbr0 HOST_IP` then `lxc network forward port add lxdbr0 HOST_IP
  tcp 80 INSTANCE_IP`. ACLs (`lxc network acl`) filter instance traffic. OVN networks (overlay
  networks across a cluster) need a separate OVN setup: see the LXD docs "How to set up OVN".

## 6. Storage

```sh
lxc storage info default
lxc storage volume list default
lxc storage volume create default backups size=50GiB
lxc storage volume attach default backups web1 /backups
```

- **ZFS** (recommended): instances are clones of the image's dataset, so they start small.
  Custom volumes get a ZFS quota (`size=`). Deleting an image whose clones still exist moves it to
  `POOL/deleted/…`: the space comes back only when the last clone is gone.
- Look under the hood read-only: `sudo zfs list -o name,used,quota -r POOL` (the pool name is the
  LXD pool's `source`). **Don't create, rename or destroy LXD's datasets with `zfs` directly**:
  LXD's database then disagrees with the disk (`lxd recover` is the way back).
- Grow a ZFS pool on a disk or partition that grew: `sudo zpool online -e POOL DEVICE`. A
  loop-file pool (`lxd init` default without a disk) grows with
  `lxc storage set default size=100GiB` (6.x).
- Other drivers: `dir` (simple, no quotas or fast snapshots), `btrfs`, `lvm` (thin), `ceph`/`cephfs`
  (clusters; needs an existing Ceph cluster: see the LXD docs "How to set up Ceph").
- Move an instance to another pool: `lxc move web1 --storage other` (stopped instance).

## 7. Snapshots, backups, copies

```sh
lxc snapshot web1 before-upgrade
lxc info web1 | sed -n '/^Snapshots/,$p'
lxc restore web1 before-upgrade
lxc config set web1 snapshots.schedule=@daily snapshots.expiry=14d snapshots.pattern=auto-%d
lxc export web1 ./web1-backup.tar.gz --instance-only
```

- Snapshots live in the same pool: **they are not backups**. A backup leaves the machine: `lxc
  export` (a tarball; `--optimized-storage` writes ZFS send streams, smaller and faster, but only
  importable into the same pool driver), or `lxc copy` to another LXD server. The file is written
  by the `lxc` client as your user, so pick a folder you can write to.
- `lxc import web1.tar.gz [NEW_NAME]` restores an export; the instance arrives **stopped**,
  with the original's **MAC address and devices**. Imported on the same host next to the original,
  the stopped copy's MAC makes the *original* fail at its next start ("MAC address … already
  defined on another NIC": measured after a host reboot). Give the copy a new MAC and remove its
  proxy devices: `lxc config unset NEW_NAME volatile.eth0.hwaddr`.
- Exports are slow for big instances (measured: 370 MB container, 54 s) and need free space in
  the backups folder: `lxc config set storage.backups_volume POOL/VOLUME` puts them on a volume.
- Incremental copies to a second server: `lxc copy web1 backup-host:web1 --refresh` (first run
  copies everything, later runs only changes; works on running containers). `--refresh` also
  copies the configuration again, **including devices and the MAC address**: a refreshed copy on
  the *same* host can't start next to the original ("MAC address … already defined on another
  NIC", measured). Use it for copies to another server.
- A plain copy on the same host gets a new MAC but the same devices: a proxy device makes it fail
  to start ("bind: address already in use", measured). Remove or change such devices on the copy:
  `lxc config device remove web1-copy http`.
- What to back up besides instances: `/var/snap/lxd/common/lxd/database` holds LXD's own
  database (instances, profiles, networks). If it is lost but the pool survives, `sudo lxd
  recover` rebuilds the records from the pool (interactive; scan, review, confirm).

## 8. Upgrades and snap channels

```sh
snap info lxd | grep -E '^(tracking|refresh-date|hold)'
sudo snap refresh --hold lxd
```

- The snap refreshes **automatically** within its channel (the daemon restarts; running
  instances keep running, per the LXD docs). On servers, hold refreshes and update in a
  maintenance window: `sudo snap refresh --hold lxd` (held forever), then `sudo snap refresh lxd`.
- **Restart only the daemon with `sudo systemctl reload snap.lxd.daemon`** (measured: instances
  keep running). **`sudo snap restart lxd` restarts every instance too** (measured: the container's
  init process changed), and `snap stop lxd` shuts them down.
- Changing series is a channel switch: `sudo snap refresh lxd --channel=6/stable` (from 5.21).
  **There's no going back**: the database schema is upgraded, and an older LXD refuses it.
  Snapshot the instances and back up the database first. Read the release notes of the series.
- `snap revert lxd` only works within the same database schema.
- In a cluster every member must run the same version; refresh them together
  (references/clustering.md). Cluster maintenance flags are a trap: `lxc cluster evacuate
  --force` means "even if quorum is lost", not "don't ask" (that is `--yes`).

## 9. Incus in short

Incus (`incus`) forked from LXD 5.x in 2023. Same model (instances, profiles, pools, projects),
same `incus launch/exec/config` verbs, but: images come from **images.linuxcontainers.org**
(`images:`), it can run OCI (Docker) images as containers, it is packaged natively by distros
(not a snap), and config keys and API extensions have diverged since. Use the Incus docs for
Incus. Moving between them: `lxc export` + `incus import` (or `lxd-to-incus` for a whole host,
one way) works for most instances; test with one first.

More: [references/config-keys.md](references/config-keys.md) (common keys and values),
[references/clustering.md](references/clustering.md),
[references/troubleshooting.md](references/troubleshooting.md).
