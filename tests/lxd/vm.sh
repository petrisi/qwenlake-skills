#!/bin/sh
# Throwaway LXD test VMs for the qwenlake-skills lxd skill. Everything lives in this folder.
#   sh vm.sh start NAME SSHPORT   create (first time) and boot a VM; ssh -p SSHPORT ubuntu@127.0.0.1
#   sh vm.sh stop NAME
#   sh vm.sh destroy NAME          stop it and delete its disks and seed (named files only)
# Disks are overlays on the verified Ubuntu 26.04 cloud image; cloud-init is seeded over HTTP
# (QEMU user networking reaches the host's 127.0.0.1 as 10.0.2.2), so no ISO tools are needed.
set -eu
D=${VMDIR:?set VMDIR to the folder with the cloud image}
BASE="$D/ubuntu-26.04-server-cloudimg-amd64.img"
cmd=$1; name=$2

case "$cmd" in
start)
  port=$3
  [ -f "$D/id_ed25519" ] || ssh-keygen -q -t ed25519 -N '' -C qwenlake-lxd-test -f "$D/id_ed25519"
  if [ ! -f "$D/$name.qcow2" ]; then
    qemu-img create -q -f qcow2 -b "$BASE" -F qcow2 "$D/$name.qcow2" 40G
    qemu-img create -q -f qcow2 "$D/$name-zfs.qcow2" 20G
  fi
  n=$(printf '%s' "$name" | tr -dc 0-9); mac=$(printf '52:54:00:77:00:%02x' "$n")
  seed="$D/seed-$name"; mkdir -p "$seed"
  printf 'instance-id: %s\nlocal-hostname: %s\n' "$name" "$name" > "$seed/meta-data"
  cat > "$seed/user-data" <<EOF
#cloud-config
ssh_authorized_keys:
  - $(cat "$D/id_ed25519.pub")
package_update: true
packages: [zfsutils-linux, jq]
write_files:
  - path: /etc/netplan/60-lan.yaml
    permissions: '0600'
    content: |
      network:
        version: 2
        ethernets:
          lan:
            match: {macaddress: "$mac"}
            set-name: lan0
            addresses: [192.168.77.$((10 + n))/24]
runcmd: [netplan apply]
EOF
  printf '' > "$seed/vendor-data"
  # Seed server: only while booting (cloud-init fetches once).
  python3 -m http.server --bind 127.0.0.1 --directory "$seed" "$((port + 1000))" >/dev/null 2>&1 &
  echo $! > "$D/$name-seed.pid"
  # Second NIC on a private virtual LAN shared by all test VMs (QEMU multicast socket; no host
  # privileges or interfaces). Its address comes from the VM number: lxd1 → 192.168.77.11.
  n=$(printf '%s' "$name" | tr -dc 0-9); mac=$(printf '52:54:00:77:00:%02x' "$n")
  qemu-system-x86_64 -name "$name" -machine q35,accel=kvm -cpu host -smp 4 -m "${MEM:-8192}" \
    -netdev socket,id=n1,mcast=230.0.77.1:7777,localaddr=127.0.0.1 -device virtio-net-pci,netdev=n1,mac="$mac" \
    -drive file="$D/$name.qcow2",if=virtio -drive file="$D/$name-zfs.qcow2",if=virtio \
    -netdev user,id=n0,hostfwd=tcp:127.0.0.1:"$port"-:22 -device virtio-net-pci,netdev=n0 \
    -smbios "type=1,serial=ds=nocloud;s=http://10.0.2.2:$((port + 1000))/" \
    -display none -daemonize -pidfile "$D/$name.pid" -serial file:"$D/$name-console.log"
  echo "started $name (ssh -p $port ubuntu@127.0.0.1 -i $D/id_ed25519)"
  ;;
stop)
  [ -f "$D/$name.pid" ] && kill "$(cat "$D/$name.pid")" 2>/dev/null || true
  [ -f "$D/$name-seed.pid" ] && kill "$(cat "$D/$name-seed.pid")" 2>/dev/null || true
  rm -f -- "$D/$name.pid" "$D/$name-seed.pid"
  echo "stopped $name"
  ;;
destroy)
  sh "$0" stop "$name" >/dev/null
  rm -f -- "$D/$name.qcow2" "$D/$name-zfs.qcow2" "$D/$name-console.log" "$D/seed-$name/meta-data" "$D/seed-$name/user-data" "$D/seed-$name/vendor-data"
  rmdir -- "$D/seed-$name" 2>/dev/null || true
  echo "destroyed $name"
  ;;
esac
