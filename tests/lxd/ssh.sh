#!/bin/sh
# ssh into a test VM: sh ssh.sh PORT [command…]
D=${VMDIR:?set VMDIR}; p=$1; shift
exec ssh -q -o IdentitiesOnly=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile="$D/known_hosts" -o ConnectTimeout=5 -i "$D/id_ed25519" -p "$p" ubuntu@127.0.0.1 "$@"
