# New Server Ping Fail

Dec 18th, 2026
I decided to try to use cluade to fully build a new server for me (mostly for fun). Claude does not have access to anything so I copy and pasted the code for it.
Right away I had an issue where an initial ping failed upon build. I shouldn't blame claude. I did make edits to the code it gave me but I missed that it gave my container a CIDR of /24 when it should have been /26.
I did specifically tell it which subnet to use so I am surprised it used /24 any ways.

I ran:  
`IP=<container-IP>; GW=<router-IP>; DNS=<pi-hole-IP>`

`pct create <ID> local:vztmpl/debian-13-standard_13.6-1_amd64.tar.zst \  
  --hostname glpi --unprivileged 1 --features nesting=1 \  
  --cores 2 --memory 2048 --swap 512 \  
  --rootfs local-lvm:20 \  
  --net0 name=eth0,bridge=vmbr0,ip=$IP/24,gw=$GW \  
  --nameserver $DNS --onboot 1 --password  
pct start 601  
pct exec 601 -- ping -c2 deb.debian.org  
pct exec 601 -- ping -c2 $GW`  

## Symptom
New server couldn't ping gateway

## Diagnosis

Logged into the new server.

`ping <proxmox-IP>` this worked.
`ping <router-IP>` Failed.
`ping 8.8.8.8` This also worked. 

 `ip a` my ip address was `<container-IP>/24`

## Fix

Corrected the CIDR and rebooted. re-ran ping tests which all behaved appropriately. 

## Future prevention
Don't run AI code (unless you are in a sandbox just having fun). 
