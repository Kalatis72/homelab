# Everything Everywhere All at Once (got very very slow)
**Symptom** 
Some processes were incredibly slow. Not so slow that it was vital to fix. I have kids so I have to pick my battles sometimes. 
- Booting VM or opening any application in the VM
- Taking screenshots (30+ seconds or occasionally timed out)
- Accessing services via browser or mobile app (unreachable at times)

However, once the game server went live everything became unbearably slow.

**Impact** 
Myself and friends accessing game server. 

**Diagnosis** 
First I started with ensuring that the hypervisor had sufficient resources. I noticed: 
- CPU usage rarely crossed over 2% (average hourly).
- RAM usage rarely crossed over 10%. (average hourly excluding VM usage).

I checked each containers RAM/CPU/Swap usage but nothing seemed insufficiently powered.
I tried increasing RAM (from 8GB to 12GB) to the VM with no impact to performance.
I tried shutting down various LXCs to try to measure an impact to performance. Shutting down the game server had the most impact but everything was still far slower than it should be given that the CPU and RAM were both under utilized.

I noticed that the Proxmox summary was reporting spikes in IO delay, IO pressure stall, and memory pressure stall. At the time I had only recently learned about SMART and did not have old SMART reports to compare with. Running SMART scans taught me some interesting things but nothing stood out to me. 

 **Root cause**  
It was a faulty SSD. 

**Fix**  
Given that everything seemed to have sufficient resources I decided that I would try cloning my SSD to a new drive and see what happens. I put a Clonezilla iso on my dedicated Ventoy USB. I then sacrificed an old laptops SSD and cloned the main drive. I then removed the old drive, put the new drive in its place and booted. 

Booting off the new SSD immediately revealed that all problems were solved. Screenshots became instant. Game server stopped disconnecting users. Glance dashboard showed services responding in 1ms - 30ms rather than 1500ms - time out. 
**Prevention** 
Regular SMART scans and reports were scheduled with smartd.
