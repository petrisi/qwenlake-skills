#!/usr/bin/env python3
"""Run the single-host sh blocks of the lxd skill verbatim inside a throwaway QEMU VM, and check
the measured claims. Nothing is installed on the host: LXD runs in the VM.

Usage: tests/lxd/run.py VMDIR [--keep] [--skip-docker]   (exit 0 = all passed)

VMDIR is a folder holding the Ubuntu 26.04 cloud image (ubuntu-26.04-server-cloudimg-amd64.img,
SHA-256 checked against cloud-images.ubuntu.com); tests/lxd/vm.sh keeps its VM disks there. The run
creates VM "lxd9" (8 GB RAM, ZFS on its own 20 GB disk, nested KVM), installs LXD 6/stable, runs
the blocks, and stops the VM (--keep leaves it running). The Docker check reboots the VM twice.
Clustering (references/clustering.md) was measured by hand on three VMs; see that file.
"""
import re
import subprocess
import sys
import time
from pathlib import Path

SKILL = Path(__file__).resolve().parents[2] / "skills" / "lxd"
VMDIR = Path(sys.argv[1]).resolve()
HERE = Path(__file__).resolve().parent
ENV = dict(__import__("os").environ, VMDIR=str(VMDIR))
KEEP = "--keep" in sys.argv
NAME, PORT = "lxd9", 2209
results = []


def record(name, ok, detail=""):
    results.append(bool(ok))
    print(f"  {'ok  ' if ok else 'FAIL'}  {name}{'' if ok else '  — ' + str(detail)[-700:]}", flush=True)


def vm(cmd, timeout=900):
    """Run a shell command in the VM as the ubuntu user (in the lxd group)."""
    # Each call is a new SSH login, so group changes (lxd) apply without sg/newgrp.
    return subprocess.run(["sh", str(HERE / "ssh.sh"), str(PORT), f"cd ~ && {cmd}"],
                          capture_output=True, text=True, timeout=timeout, env=ENV)


def run(name, block, timeout=1800):
    r = vm("set -e\n" + block, timeout)
    record(f"{name} runs verbatim", r.returncode == 0, r.stderr or r.stdout)
    return r


def blocks(md):
    return re.findall(r"```sh\n(.*?)```", md.read_text(), re.S)


def pick(bl, needle):
    found = [b for b in bl if needle in b]
    assert len(found) == 1, f"{needle!r} matches {len(found)} blocks"
    return found[0]


def wait_ssh():
    for _ in range(90):
        if vm("true", 20).returncode == 0:
            return True
        time.sleep(5)
    return False


S = blocks(SKILL / "SKILL.md")
TR = blocks(SKILL / "references/troubleshooting.md")
subprocess.run(["sh", str(HERE / "vm.sh"), "destroy", NAME], env=ENV)  # always a fresh VM
subprocess.run(["sh", str(HERE / "vm.sh"), "start", NAME, str(PORT)], check=True, env=ENV)
try:
    assert wait_ssh(), "VM did not come up"
    r = vm("cloud-init status --wait >/dev/null; sudo snap install lxd --channel=6/stable >/dev/null && sudo usermod -aG lxd ubuntu && lxd --version")
    record("LXD 6/stable installed", "LTS" in r.stdout, r.stdout + r.stderr)
    r = vm("""cat <<'EOF' | sudo lxd init --preseed
storage_pools:
- {name: default, driver: zfs, config: {source: /dev/vdb}}
networks:
- {name: lxdbr0, type: bridge, config: {ipv4.address: auto, ipv6.address: none}}
profiles:
- name: default
  devices:
    root: {path: /, pool: default, type: disk}
    eth0: {name: eth0, network: lxdbr0, type: nic}
EOF""")
    record("lxd init (ZFS on /dev/vdb)", r.returncode == 0, r.stderr)

    # 1. orient
    r = run("1 orient", pick(S, "lxc project list"))
    record("(1) version, snap channel and pool shown", "6/stable" in r.stdout and "zfs" in r.stdout, r.stdout)

    # 3. instances (fixture: site.conf for file push)
    vm("printf 'server { listen 81; }\\n' > site.conf")
    r = run("3 instances", pick(S, "lxc launch ubuntu:26.04 web1"), 2400)
    record("(3) web1 container and vm1 VM running", r.stdout.count("RUNNING") >= 2, r.stdout)
    r = vm("lxc exec web1 -- test -f /etc/nginx/sites-available/site.conf && lxc config get web1 limits.cpu")
    record("(3) file pushed, limits set", r.stdout.strip() == "2", r.stdout + r.stderr)
    r = run("1 expanded config", pick(S, "lxc config show web1 --expanded"))
    record("(1) expanded config includes profile devices", "eth0:" in r.stdout and "root:" in r.stdout, r.stdout[:300])
    r = vm("lxc image list images: debian/13 -c l -f csv | head -1; lxc remote get-default; lxc remote list -f csv | grep '^images,'")
    record("(claim) images: is images.lxd.canonical.com and has debian/13", "images.lxd.canonical.com" in r.stdout and "debian/13" in r.stdout, r.stdout)

    # 4. devices
    vm("sudo mkdir -p /srv/data && echo hi | sudo tee /srv/data/f >/dev/null")
    r = run("4 devices", pick(S, "lxc config device add web1 data disk"))
    r = vm("lxc exec web1 -- stat -c %u /data/f; curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8080/")
    record("(4) shifted folder shows host owner (root); proxy forwards 8080", r.stdout.split() == ["0", "200"], r.stdout + r.stderr)

    # 5. networks
    r = run("5 networks", pick(S, "lxc network list-leases lxdbr0"))
    record("(5) leases list web1", "web1" in r.stdout, r.stdout[-300:])

    # 6. storage
    r = run("6 storage", pick(S, "lxc storage volume create default backups size=50GiB"))
    r = vm("lxc exec web1 -- df -h /backups | tail -1; sudo zfs get -H -o value quota default/custom/default_backups")
    record("(6) custom volume attached with ZFS quota", "/backups" in r.stdout and "50G" in r.stdout, r.stdout)

    # 7. snapshots and backups
    r = run("7 snapshots/export", pick(S, "lxc snapshot web1 before-upgrade"), 2400)
    record("(7) snapshot listed, schedule set, export written",
           "before-upgrade" in r.stdout and vm("lxc config get web1 snapshots.schedule").stdout.strip() == "@daily"
           and vm("test -s web1-backup.tar.gz").returncode == 0, r.stdout[-300:])
    r = vm("lxc import web1-backup.tar.gz web1-imported && lxc config get web1-imported volatile.eth0.hwaddr && lxc config get web1 volatile.eth0.hwaddr && lxc list web1-imported -c s -f csv", 1200)
    macs = r.stdout.split()
    record("(claim) import arrives stopped with the original's MAC", len(macs) == 3 and macs[0] == macs[1] and macs[2] == "STOPPED", r.stdout + r.stderr)
    r = vm("lxc restart web1 --force 2>&1")
    record("(claim) the original then fails to start (MAC already defined)", "already defined on another NIC" in r.stdout, r.stdout)
    r = vm("lxc config unset web1-imported volatile.eth0.hwaddr && lxc config device remove web1-imported http >/dev/null && lxc start web1 && lxc start web1-imported && lxc list -c ns -f csv | grep -c RUNNING")
    record("(claim) new MAC + no proxy on the copy: both run", r.stdout.strip().endswith("3"), r.stdout + r.stderr)
    r = vm("lxc copy web1 web1-copy >/dev/null && lxc config device remove web1-copy http >/dev/null && lxc copy web1 web1-copy --refresh >/dev/null && lxc start web1-copy 2>&1 | head -1", 1200)
    record("(claim) a refreshed copy brings back the MAC and can't start beside the original", "already defined on another NIC" in r.stdout, r.stdout)
    vm("lxc delete web1-copy --force; lxc delete web1-imported --force")

    # 8. upgrades
    r = run("8 snap hold", pick(S, "sudo snap refresh --hold lxd"))
    r = vm("snap info lxd | grep '^hold'")
    record("(8) refreshes held", "forever" in r.stdout, r.stdout)
    pid1 = "lxc exec web1 -- cut -d' ' -f22 /proc/1/stat"
    a = vm(pid1).stdout.strip()
    vm("sudo systemctl reload snap.lxd.daemon; sleep 20")
    b = vm(pid1).stdout.strip()
    vm("sudo snap restart lxd >/dev/null 2>&1; sleep 25")
    c = vm(pid1).stdout.strip()
    record("(claim) systemctl reload keeps instances; snap restart restarts them", a and a == b and c and c != b, (a, b, c))

    # troubleshooting
    r = run("troubleshooting logs", pick(TR, "lxc warning list"))

    # Docker on the same host (two reboots)
    if "--skip-docker" not in sys.argv:
        r = vm("sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq docker.io >/dev/null 2>&1; sudo systemctl reboot")
        time.sleep(20)
        wait_ssh()
        time.sleep(40)
        r = vm(pick(S, "sudo iptables -S FORWARD | head -1") + "; lxc exec web1 -- timeout 8 curl -s -4 -o /dev/null -w '%{http_code}' https://cloud-images.ubuntu.com/; echo \" rc=$?\"")
        record("(claim) after a reboot with Docker: FORWARD DROP, no outbound traffic", "-P FORWARD DROP" in r.stdout and "rc=0" not in r.stdout, r.stdout)
        vm("echo 'net.ipv4.ip_forward=1' | sudo tee /etc/sysctl.d/60-ip-forward.conf >/dev/null; sudo systemctl reboot")
        time.sleep(20)
        wait_ssh()
        time.sleep(40)
        r = vm("sudo iptables -S FORWARD | head -1; lxc exec web1 -- timeout 8 curl -s -4 -o /dev/null -w '%{http_code}' https://cloud-images.ubuntu.com/")
        record("(claim) ip_forward at boot: Docker leaves ACCEPT, instances online", "-P FORWARD ACCEPT" in r.stdout and r.stdout.strip().endswith("200"), r.stdout)
finally:
    if not KEEP:
        subprocess.run(["sh", str(HERE / "vm.sh"), "stop", NAME], env=ENV)

print(f"checks: {sum(results)} ok, {len(results) - sum(results)} failed")
sys.exit(0 if all(results) else 1)
