# LXD clustering

Measured with LXD 6.10.3 on three VMs (ZFS on each member's own disk).

## Form a cluster

On the first member (an existing server with instances works too):

```sh
lxc config set core.https_address 192.168.77.11:8443
lxc cluster enable lxd1
lxc cluster add lxd2
```

`cluster add` prints a one-time join token. On the new member (fresh LXD, no instances), join
with a preseed; member-specific values such as the ZFS disk go in `member_config`:

```yaml
cluster:
  enabled: true
  server_address: 192.168.77.12:8443
  cluster_token: <token from lxc cluster add>
  member_config:
  - entity: storage-pool
    name: default
    key: source
    value: /dev/vdb
```

`sudo lxd init --preseed < join.yaml`, then `lxc cluster list` on any member.

- With three or more members, three are `database-voter`s and one of them is the leader; the
  leader role moves by itself (measured: it moved to the newest member, then back when it died).
- Every member must run the **same LXD version**; an upgraded member waits until the others
  match, and the cluster API is unavailable meanwhile (LXD docs; not reproduced here, all test
  members ran 6.10.3).
- Place an instance: `lxc launch IMAGE NAME --target lxd2`; `lxc list -c nsL` shows the member.

## Maintenance: evacuate and restore

```sh
lxc cluster evacuate lxd2 --yes
lxc cluster list
lxc cluster restore lxd2 --force
```

- **The flags differ, and `--force` means different things** (LXD 6.10):
  `evacuate --yes` skips the confirmation; **`evacuate --force` allows the evacuation even if the
  cluster loses its database quorum** (don't use it to skip the question). `restore --force` is
  the one that skips the confirmation (`restore` has no `--yes`). Without them, both ask and fail
  with `Error: EOF` when there is no terminal (measured).
- Evacuation stops each instance, moves it to another member (over the network for local ZFS),
  and starts it there: measured 34 s for a small container, data kept. `restore` moves them back
  (21 s). `--action stop` only stops them (they stay on the member), `--action live-migrate` for
  VMs with `migration.stateful=true`.
- Per instance: `cluster.evacuate=stop|migrate|live-migrate|auto` controls what evacuation does.

## Upgrading a cluster

Hold refreshes on every member (`sudo snap refresh --hold lxd`), then refresh them one after
another within a short window: `sudo snap refresh lxd` on each (LXD docs; the version-skew wait
wasn't reproduced here). Running instances keep running through a refresh (LXD docs); to restart
only the daemon use `sudo systemctl reload snap.lxd.daemon`, never `snap restart lxd`, which
restarts the instances too (measured).

## A member died

```sh
lxc cluster list
lxc cluster remove lxd3 --force --yes
```

- With 3 members, losing 1 keeps quorum: the others stay fully operational, the dead one shows
  `OFFLINE` (measured, after ~40 s). Its instances are unavailable (local storage); instances on
  Ceph could be moved (`lxc move NAME --target lxd1`).
- `cluster remove --force` drops a member that can't be reached; its instances and volumes are
  deleted from the database (their data stays on that machine's disk). `--yes` skips the question.
  Before reusing that machine, wipe its LXD (`sudo snap remove --purge lxd`) and its pool disk.
- Losing quorum (2 of 3 down): the database is read-only; `lxd cluster recover-from-quorum-loss`
  on the most up-to-date member is the documented way back (rare; read the docs first).

## Networking and storage in a cluster

- Managed bridges are per member (each has its own `lxdbr0` with the same config). Cross-member
  instance networks need OVN (`lxc network create NAME --type=ovn`, after installing OVN on all
  members; LXD docs "How to set up OVN with LXD").
- Local pools (ZFS, dir, LVM) exist on every member; moving an instance copies its data.
  Ceph/CephFS pools are shared, so moves and evacuations are fast (LXD docs "How to set up Ceph").
