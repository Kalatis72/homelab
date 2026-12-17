# Photo frame could not mount a Samba share  
Dec 17th, 2026  
Addresses below are placeholders: `<frame-ip>` is the frame and `<container-ip>` is the Samba container.

**Symptom**

A Pix-Star digital photo frame's Samba (client mode) setup could not mount a share (which I had entered as `<frame-ip>/mnt/photoframe`) made for family photos. The Proxmox host could ping the frame, so basic connectivity was fine.  

I was gifted the frame in 2022 and attempted to mount the share multiple times over the years. I decided, now that I am a *CompTIA certified technician*, I can't let this problem get the best of me. Using my new skills I was going to set up my 4-year-old Christmas gift. 

**Impact**

The photo frame could not load photos from the share. Photos could only be viewed by uploading them to a USB stick and plugging it into the device. The USB stick in question was visible from the front of the frame so this solution was *ugly*.

**Diagnosis**

Given that I had attempted many fixes over the years, I started with a factory reset and entered the Samba share information again. Same failure as always. 

So I read the vendor (Pix-Star) documentation. I found that the vendor recommends samba shares contain `ntlm auth = yes` if samba shares fail. After some reading, I found that `ntlm` is quite a bit older and less secure than SMB2.0 or SMB3.0 and I did not feel comfortable using the vendors recommendation. 

I spun up a new LXC with Debian 13. The idea was to make a bridge between the device and the file system. That way, if the device was compromised due to `ntlm` vulnrabilities, only the single directory containing a copy of some family photos would be exposed. I created a mount point at `/mnt/photoframe`. Then I installed samba to the new container. Created a new samba user/password and tried the vendor-documented compatibility settings in the new container. I enabled `ntlm auth = yes` in my `[Frame]` share but the frame still failed. **Ruled out: Vendor fix alone**

Next, I pinged the device (on the IoT VLAN) from the container (on the general VLAN). Success. But I didn't think that was enough. In my mind, I couldn't verify that the device could initiate a ping to the container. To be safe I moved the device to the general VLAN and disabled my ip specific firewall rule. The container could ping the frame, and the failure did not change. **Ruled out: firewall and basic routing.**

I gave AI my share definition and asked for help. It suggested that I try adding `server min protocol = NT1` and then run `systemctl enable --now nmbd` on the container. It suggested I try one at a time and then both in addition to the `ntlm auth = yes` line I added earlier. The frame still failed with all three enabled.

In the same spirit that led me to ruling out the firewall. I decided to give the directory the ol' `chmod -R 777` to test permissions. No change. 

Then I used my desktop to attempt the samba connection to the container. I tried `smbclient //<container-ip>/mnt/photoframe -U <account>` returned a request for the password which I entered. I got a `NT_STATUS_BAD_NETWORK_NAME` error. I asked AI for help and it informed me that a share connection happens after login. So I could log in but something else was wrong. **Ruled out: new credentials.**

I compared the share definition with the folder. I thought maybe I messed something up while troubleshooting. I googled `NT_STATUS_BAD_NETWORK_NAME` over and over. I looked at other samba shares files and configurations I use across the homelab. Only then did I notice that I only access other smb shares with a share name not a file path.

I opened my terminal and tried logging in from the desktop again. Only this time I tried `smbclient //<container-ip>/frame -U <account>` with the password. **Success.** `cd /mnt`. **Success.** `ls -la` returned my `photoframe` directory. **Success.**

I corrected the directory permissions. Re-logged with the terminal. **Success.**

I moved the device back to the IoT VLAN and re-enabled my firewall. Re-logged with the terminal. **Success.**

Tested the effects of enabling/disabling `ntlm auth = yes`, `server min protocol = NT1`, and running `systemctl enable/disable --now nmbd`. **Mostly failures.** I could only log in with all three enabled. 

**Root cause**

Two problems were stacked, and one was my of my own creation.

The frame only speaks the old SMB stack. It needed all three of `ntlm auth = yes`, `server min protocol = NT1`, and the `nmbd` service. Samba 4.22 turns the first two off by default. 

AND, the server accepted the login but could not find a usable share because I was using a path in place of the share name. 

**Fix**

Kept all three legacy settings on and accessed the share via the device using a share name instead of a path.
