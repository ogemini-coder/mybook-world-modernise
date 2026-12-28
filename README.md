# WD My Book World Edition (White Light) Modernisation Pack

Static, drop-in ARMv5TE (`musl`) binaries, configs, init scripts, and reproducible cross-compile scripts to make a 2006-era **Western Digital My Book World Edition (White Light)** usable with modern SSH clients and Windows 10/11 without replacing the stock firmware or opening the case.

## Target Hardware & Firmware

- **Device:** WD My Book World Edition (White Light), single-bay (`WDH1NC`) or dual-bay (`WDH2NC`)
- **SoC / CPU:** Oxford / PLX OX810SE (`ARM926EJ-S`, `armv5tejl`, 128 MB RAM)
- **Stock Firmware:** `01.02.14` (Linux `2.6.24.4`, glibc `2.3.4`)

All prebuilt binaries are **statically linked, non-PIE, stripped ARMv5TE EABI5** executables compiled with `armv5l-linux-musleabi-cross` and verified to contain no 64-bit kernel atomic helpers (`__kernel_cmpxchg64`), which do not exist on Linux 2.6.24.

## What Is Included

| Component | Version | Purpose | Path |
| --- | --- | --- | --- |
| **Dropbear** (`dropbearmulti`) | `2026.95` | Modern SSH server/client (`ed25519`, `curve25519`, `chacha20-poly1305`, post-quantum hybrid KEX `mlkem768x25519` / `sntrup761x25519`) | `bin/dropbearmulti` |
| **OpenSSH `sftp-server`** | `9.9p2` | Modern SFTP subsystem so OpenSSH 9+ `scp` / `scp -r` and `sftp` work cleanly with Dropbear | `bin/sftp-server` |
| **Samba** (`smbd`, `nmbd`, `smbpasswd`, `pdbedit`, `testparm`) | `3.6.25` | **SMBv2 (`0x0202`, SMB 2.0.2)** file sharing compatible with Windows 10/11 without enabling SMBv1 | `bin/samba36/` |
| **BusyBox** | `1.38.0` | Modern side-by-side CLI utilities (keeps stock `/bin/busybox` v1.1.1 untouched so WD boot scripts never break) | `bin/busybox` |
| **rsync** | `3.5.2` | Modern rsync (protocol 33, `xxhash` + `zlib`, fixes legacy CVEs, works over Dropbear SSH) | `bin/rsync` |
| **lftp** | `4.9.3` | Modern FTPS/HTTPS/SFTP client statically linked with **OpenSSL 3.5.10** (TLS 1.2/1.3) + Mozilla CA bundle | `bin/lftp`, `config/cacert.pem` |
| **smartmontools** (`smartctl`, `smartd`) | `7.5` | Disk SMART health/attribute monitoring (use `-d sat` on the OX810SE SATA controller) | `bin/smartctl`, `bin/smartd` |
| **ncdu** | `1.22` | Fast interactive disk usage analyser (ncurses 6.5 with compiled-in terminfo fallbacks) | `bin/ncdu` |
| **htop** | `3.5.3` | Interactive process viewer (ncurses 6.5 with compiled-in terminfo fallbacks, Linux 2.6.24-safe) | `bin/htop` |
| **iperf** (iperf2) | `2.2.2` | Network throughput benchmark server/client (compatible with iperf 2.x devices) | `bin/iperf` |
| **iperf3** | `3.22.2` | Modern iperf3 network throughput server/client (built without OpenSSL/stdatomic for Linux 2.6.24) | `bin/iperf3` |
| **aria2** (`aria2c`) | `1.37.0` | Lightweight CLI HTTP/HTTPS (TLS 1.3) & BitTorrent/DHT/Magnet downloader (OpenSSL 3.5.10 + internal ARC4) | `bin/aria2c`, `config/aria2.conf` |
| **ReadyMedia (MiniDLNA)** | `1.3.3` | Lightweight DLNA/UPnP media server replacing Twonky (SQLite 3.47.2, FFmpeg 6.1.2 demuxers, FLAC/Vorbis/ID3/EXIF/JPEG) | `bin/minidlnad`, `config/minidlna.conf`, `init.d/S91minidlna` |
| **Init scripts** | - | Boot-persistent startup scripts that leave stock daemons untouched for easy rollback | `init.d/` |
| **Samba config** | - | Clean `smb36.conf` with SMBv2 enabled and commented templates for adding your own shares | `config/smb36.conf` |
| **Build scripts** | - | Reproducible x86_64 Linux cross-compile scripts for all components | `scripts/` |

Checksums for all prebuilt binaries are in [`SHA256SUMS`](SHA256SUMS).

---

## Prerequisites

1. SSH enabled on the NAS (stock Web UI: Advanced Mode -> Network -> SSH Access).
2. Because stock OpenSSH only offers legacy SHA-1 algorithms, connect initially with explicit legacy flags (replace `<NAS_IP>` with your NAS IP):
   ```sh
   ssh -o KexAlgorithms=+diffie-hellman-group14-sha1 \
       -o HostKeyAlgorithms=+ssh-rsa \
       -o PubkeyAcceptedAlgorithms=+ssh-rsa \
       -o Ciphers=+aes128-cbc,3des-cbc \
       -o MACs=+hmac-sha1 \
       root@<NAS_IP>
   ```
   For initial file copies before Dropbear is running, use `scp -O` with the same `-o` flags.
3. Back up anything important before making changes.

---

## Installation Guide

### Step 1: Install Modern SSH (Dropbear 2026.95)

1. On the NAS, create `/usr/local/sbin` if it does not exist:
   ```sh
   mkdir -p /usr/local/sbin
   ```
2. From your host, copy `dropbearmulti` and `S51dropbear` to the NAS (using the legacy `scp -O` flags above):
   ```sh
   scp -O <legacy-flags> bin/dropbearmulti root@<NAS_IP>:/usr/local/sbin/dropbearmulti
   scp -O <legacy-flags> init.d/S51dropbear root@<NAS_IP>:/etc/init.d/S51dropbear
   ```
3. On the NAS, make them executable and start Dropbear on port `2222` first (keeps stock SSH on port `22` as a safety net):
   ```sh
   chmod +x /usr/local/sbin/dropbearmulti /etc/init.d/S51dropbear
   /etc/init.d/S51dropbear start
   ```
4. From your host, verify plain modern SSH works with no legacy flags:
   ```sh
   ssh -p 2222 root@<NAS_IP>
   ```
5. **(Optional) Move Dropbear to port 22:** once confirmed working, disable stock `S50sshd`, change `PORT=2222` to `PORT=22` in `/etc/init.d/S51dropbear`, and restart:
   ```sh
   /etc/init.d/S50sshd stop
   rm -f /etc/init.d/S50sshd   # symlink to _SK50sshd; stock script remains intact
   sed -i 's/^PORT=2222/PORT=22/' /etc/init.d/S51dropbear
   /etc/init.d/S51dropbear restart
   ```
   *(If your SSH client warns about a changed host key for `<NAS_IP>`, run `ssh-keygen -R <NAS_IP>`.)*

---

### Step 2: Install Modern `sftp-server` (OpenSSH 9.9p2)

Dropbear delegates SFTP (and OpenSSH 9+ `scp`) to `/usr/sbin/sftp-server`. Replacing WD's 2008 binary fixes `scp -r` into new directories and modern SFTP clients.

1. From your host (plain `scp`, no legacy flags needed once Dropbear is on port 22):
   ```sh
   scp bin/sftp-server root@<NAS_IP>:/tmp/sftp-server
   ```
2. On the NAS (keeps a backup of the stock binary):
   ```sh
   mv /usr/sbin/sftp-server /usr/sbin/sftp-server.orig
   mv /tmp/sftp-server /usr/sbin/sftp-server
   chmod +x /usr/sbin/sftp-server
   ```
   No Dropbear restart is required.

---

### Step 3: Install Samba 3.6.25 (SMBv2)

Stock `/usr/sbin/smbd` and `/etc/samba/smb.conf` are left untouched so you can roll back in seconds.

1. On the NAS, create the target directory:
   ```sh
   mkdir -p /usr/local/samba36
   ```
2. Edit `config/smb36.conf` locally to add your shares (see the commented templates at the bottom of [`config/smb36.conf`](config/smb36.conf)).
3. Copy the Samba 3.6 binaries, config, and init script to the NAS:
   ```sh
   scp bin/samba36/* root@<NAS_IP>:/usr/local/samba36/
   scp config/smb36.conf root@<NAS_IP>:/etc/samba/smb36.conf
   scp init.d/S90smbd36 root@<NAS_IP>:/etc/init.d/S90smbd36
   ```
4. On the NAS, install the codepages, set permissions, and validate the config:
   ```sh
   chmod +x /usr/local/samba36/smbd /usr/local/samba36/nmbd \
            /usr/local/samba36/smbpasswd /usr/local/samba36/pdbedit \
            /usr/local/samba36/testparm /etc/init.d/S90smbd36
   cp /usr/local/samba36/*.dat /etc/samba/
   /usr/local/samba36/testparm -s /etc/samba/smb36.conf
   ```
5. Stop stock Samba and start Samba 3.6:
   ```sh
   /etc/init.d/S90smbd stop
   /etc/init.d/S90smbd36 start
   chmod 0755 /var/lock/samba
   /etc/init.d/S90smbd36 status
   ```
6. Test from Windows Explorer (`\\<NAS_IP>\Public` or your custom share).
   - Note for **Windows 11 24H2+**: Microsoft disables unauthenticated guest SMB logons by default. Either use a password-protected share (Example B in `smb36.conf`) and sign in with your NAS user, or add a Samba user with:
     ```sh
     /usr/local/samba36/smbpasswd -c /etc/samba/smb36.conf -a <username>
     ```
7. Make Samba 3.6 persistent across reboots by disabling the stock init script (using WD's `_SK` naming convention):
   ```sh
   mv /etc/init.d/S90smbd /etc/init.d/_SK90smbd
   ```
   *(If you previously installed Optware, also check `/opt/etc/init.d/` for `S08samba` or similar and disable it with `mv /opt/etc/init.d/S08samba /opt/etc/init.d/_S08samba && chmod -x /opt/etc/init.d/_S08samba`, otherwise Optware's old Samba will grab port 445 on boot before `S90smbd36` starts.)*
8. Reboot the NAS and confirm both SSH and SMBv2 come back cleanly.

---

### Step 4: Install Modern CLI Tools (`busybox 1.38.0`, `rsync 3.5.2`, `lftp 4.9.3`, `smartmontools 7.5`, `ncdu 1.22`, `htop 3.5.3`, `iperf 2.2.2`, `iperf3 3.22.2`, `aria2 1.37.0`)

All install into `/usr/local/bin/` side-by-side so stock `/bin/busybox` (v1.1.1) and WD's init scripts remain untouched.

1. On the NAS, create target directories:
   ```sh
   mkdir -p /usr/local/bin /etc/ssl/certs
   ```
2. From your host, copy the binaries and Mozilla CA bundle:
   ```sh
   scp bin/busybox bin/rsync bin/lftp bin/smartctl bin/smartd bin/ncdu bin/htop bin/iperf bin/iperf3 bin/aria2c root@<NAS_IP>:/usr/local/bin/
   scp config/cacert.pem root@<NAS_IP>:/etc/ssl/certs/cacert.pem
   ```
3. On the NAS, set permissions, link `cert.pem` for OpenSSL's default CA path, and verify:
   ```sh
   chmod +x /usr/local/bin/busybox /usr/local/bin/rsync /usr/local/bin/lftp \
            /usr/local/bin/smartctl /usr/local/bin/smartd /usr/local/bin/ncdu /usr/local/bin/htop /usr/local/bin/iperf /usr/local/bin/iperf3 /usr/local/bin/aria2c
   ln -sf /etc/ssl/certs/cacert.pem /etc/ssl/cert.pem
   /usr/local/bin/busybox | head -n 2
   /usr/local/bin/rsync --version | head -n 5
   /usr/local/bin/lftp --version | head -n 5
   /usr/local/bin/lftp -e "cat https://example.com | head -n 5; bye"
   /usr/local/bin/smartctl -d sat -H -A /dev/sda
   /usr/local/bin/ncdu -v
   /usr/local/bin/htop --version
   ```
4. *(Optional)* Expose BusyBox applets on demand without touching `/bin` or `/usr/bin`:
   ```sh
   mkdir -p /usr/local/bb/bin
   /usr/local/bin/busybox --install -s /usr/local/bb/bin
   ```
   Then prepend `/usr/local/bb/bin` to `PATH` interactively whenever you want modern applets.

---

### Step 5: Replace Twonky With ReadyMedia (MiniDLNA 1.3.3)

Replaces WD's legacy Twonky media server with a lightweight static MiniDLNA binary (stores its SQLite DB on `/DataVolume/.minidlna` so it survives reboots and does not fill rootfs).

1. Edit `config/minidlna.conf` locally if you want to customise `media_dir` paths.
2. From your host, copy the binary, config, and init script:
   ```sh
   scp bin/minidlnad root@<NAS_IP>:/usr/local/bin/minidlnad
   scp config/minidlna.conf root@<NAS_IP>:/etc/minidlna.conf
   scp init.d/S91minidlna root@<NAS_IP>:/etc/init.d/S91minidlna
   ```
3. On the NAS, stop and disable Twonky (using WD's `_SK` convention), then start MiniDLNA:
   ```sh
   chmod 755 /usr/local/bin/minidlnad /etc/init.d/S91minidlna
   /etc/init.d/S97twonkyserver stop || true
   [ -f /etc/init.d/S97twonkyserver ] && mv /etc/init.d/S97twonkyserver /etc/init.d/_SK97twonkyserver
   /etc/init.d/S91minidlna start
   /etc/init.d/S91minidlna status
   ```
4. Check the status page at `http://<NAS_IP>:8200/`. To force a full media rescan after changing `media_dir`, run `/etc/init.d/S91minidlna rescan`.

---

## Rollback

Because stock binaries and configs are preserved:

- **Restore stock Samba:**
  ```sh
  /etc/init.d/S90smbd36 stop
  mv /etc/init.d/S90smbd36 /etc/init.d/_SK90smbd36
  mv /etc/init.d/_SK90smbd /etc/init.d/S90smbd
  /etc/init.d/S90smbd start
  ```
- **Restore stock OpenSSH:**
  ```sh
  /etc/init.d/S51dropbear stop
  mv /etc/init.d/S51dropbear /etc/init.d/_SK51dropbear
  ln -s _SK50sshd /etc/init.d/S50sshd
  /etc/init.d/S50sshd start
  ```
- **Restore stock `sftp-server`:**
  ```sh
  mv /usr/sbin/sftp-server.orig /usr/sbin/sftp-server
  ```
- **Restore stock Twonky:**
  ```sh
  /etc/init.d/S91minidlna stop
  mv /etc/init.d/S91minidlna /etc/init.d/_SK91minidlna
  mv /etc/init.d/_SK97twonkyserver /etc/init.d/S97twonkyserver
  /etc/init.d/S97twonkyserver start
  ```

---

## Building From Source

If you prefer to compile the binaries yourself on an x86_64 Linux host (`gcc`, `make`, `curl`, `tar`, `bzip2`, `patch`, `file`):

```sh
chmod +x scripts/*.sh
./scripts/build-dropbear.sh
./scripts/build-sftp-server.sh
./scripts/build-samba36.sh
./scripts/build-busybox.sh
./scripts/build-rsync.sh
./scripts/build-lftp.sh
./scripts/build-minidlna.sh
./scripts/build-smartmontools.sh
./scripts/build-ncdu.sh
./scripts/build-htop.sh
./scripts/build-iperf2.sh
./scripts/build-iperf3.sh
./scripts/build-aria2.sh
```

Each script downloads the `armv5l-linux-musleabi-cross` toolchain and upstream release tarball into `./work/` and outputs stripped static binaries to `./out/`.

---

## Caveats & Security Notes

- **LAN only:** This replaces the userland SSH, SFTP, and SMB daemons, not the underlying Linux `2.6.24.4` kernel or WD's stock web UI. Do **not** expose this device to the internet.
- **CPU ceiling:** The OX810SE is a single-core 200 MHz ARM9 without hardware AES acceleration. SMBv2 LAN transfers are fast and reliable; encrypted `scp`/`sftp` will still be CPU-bound (~1 to 3 MB/s).
- **Web UI share management:** Because `S90smbd36` uses `/etc/samba/smb36.conf`, shares added via WD's legacy Web UI will not automatically appear in `smb36.conf`. Manage shares directly in `/etc/samba/smb36.conf`.
