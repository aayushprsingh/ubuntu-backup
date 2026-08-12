# Ubuntu 26.04 — Full Restore Guide
**Machine:** Aayush.Ubuntu | AMD Ryzen 5 5500H | 70G root partition on NVMe  
**Backup source:** `aayush@100.118.204.125:/mnt/storage/backups/ubuntu-machine`  
**Tailscale IP (HP server):** `100.118.204.125`

---

## OVERVIEW

```
Phase 0  -  Get bootable USB ready
Phase 1  -  Install Ubuntu 26.04
Phase 2  -  First boot: connect to internet
Phase 3  -  Install Tailscale & connect to HP server
Phase 4  -  Restore /home from HP server
Phase 5  -  Restore packages (dpkg, snap, pip, npm)
Phase 6  -  Restore /etc configs
Phase 7  -  Restore SSH keys, dotfiles, dotconfig
Phase 8  -  Restore services & cron jobs
Phase 9  -  Final validation
```

---

## PHASE 0 — CREATE BOOTABLE USB

### What you need
- USB drive >= 8GB (all data will be wiped)
- Ubuntu 26.04 ISO (download from ubuntu.com)

### On Linux
```bash
lsblk
# Find your USB device (e.g. sdb)
sudo dd if=~/Downloads/ubuntu-26.04-desktop-amd64.iso of=/dev/sdX bs=4M status=progress conv=fsync
sudo sync
```

### On Windows (Rufus)
1. Download Rufus from rufus.ie
2. Select USB device
3. Select Ubuntu ISO
4. Partition scheme: GPT (UEFI systems — this machine is UEFI)
5. Target system: UEFI (non-CSM)
6. Click START

### On Mac
```bash
hdiutil convert ubuntu-26.04.iso -format UDRW -o ubuntu.img
diskutil list   # find your USB (e.g. disk2)
sudo diskutil unmountDisk /dev/disk2
sudo dd if=ubuntu.img.dmg of=/dev/rdisk2 bs=1m status=progress
diskutil eject /dev/disk2
```

---

## PHASE 1 — INSTALL UBUNTU 26.04

### BIOS Entry
- Press F2 or Delete during startup, or F11/F12 for boot menu
- Disable Secure Boot temporarily if Ubuntu fails to boot

### Boot from USB
1. Plug in USB → power on → press boot menu key (F11 or F12)
2. Select your USB drive
3. Choose "Try or Install Ubuntu"

### Installer Choices

| Step | Choice |
|------|--------|
| Language | English |
| Installation type | Minimal |
| Disk setup | Manual partitioning (see below) |
| Account | Username: aayush, Hostname: Aayush.Ubuntu |

### Manual Disk Partitioning (NVMe layout)
Your disk: /dev/nvme0n1 — 477G total  
Windows is on nvme0n1p1-p3 — DO NOT TOUCH THOSE

| Partition | Mount | Size | Filesystem | Action |
|-----------|-------|------|------------|--------|
| nvme0n1p1 | /boot/efi | 200MB | fat32 | REUSE — no format (Windows EFI) |
| nvme0n1p4 | / | 70G | ext4 | FORMAT — Ubuntu root |
| nvme0n1p5 | (skip) | 780MB | — | Leave untouched |

WARNING: Do NOT format nvme0n1p1. Select "Use as EFI partition" WITHOUT format checked.

---

## PHASE 2 — FIRST BOOT: INTERNET

Connect to Wi-Fi via Settings, then:
```bash
sudo apt update && sudo apt upgrade -y
sudo apt install -y curl wget git rsync openssh-client
```

---

## PHASE 3 — INSTALL TAILSCALE

```bash
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up
# Follow browser login link printed on screen
# Approve device in Tailscale admin

ping 100.118.204.125
ssh aayush@100.118.204.125 "echo HP online"
# HP server password: 0131
```

---

## PHASE 4 — RESTORE /HOME FROM HP SERVER

```bash
rsync -az \
  --info=progress2 \
  --exclude=".cache/**" \
  --exclude=".local/share/Trash/**" \
  aayush@100.118.204.125:/mnt/storage/backups/ubuntu-machine/home/ \
  /home/aayush/

source ~/.bashrc && source ~/.profile
```

Takes 5-30 min depending on data size.

---

## PHASE 5 — RESTORE PACKAGES

### 5a. apt packages
```bash
scp aayush@100.118.204.125:/mnt/storage/backups/ubuntu-machine/manifests/latest/dpkg-selections.txt /tmp/
sudo dpkg --set-selections < /tmp/dpkg-selections.txt
sudo apt-get -y dselect-upgrade
```

### 5b. snaps
```bash
scp aayush@100.118.204.125:/mnt/storage/backups/ubuntu-machine/manifests/latest/snap-list.txt /tmp/
while IFS= read -r snap; do
  sudo snap install "$snap" 2>/dev/null || sudo snap install "$snap" --classic 2>/dev/null || echo "skipped: $snap"
done < /tmp/snap-list.txt
```

Manually if needed:
```bash
sudo snap install obsidian --classic
sudo snap install brave
sudo snap install telegram-desktop
sudo snap install thunderbird
```

### 5c. pip packages
```bash
scp aayush@100.118.204.125:/mnt/storage/backups/ubuntu-machine/manifests/latest/pip-requirements.txt /tmp/
pip3 install -r /tmp/pip-requirements.txt
```

### 5d. npm globals
```bash
curl -fsSL https://deb.nodesource.com/setup_lts.x | sudo -E bash -
sudo apt-get install -y nodejs
scp aayush@100.118.204.125:/mnt/storage/backups/ubuntu-machine/manifests/latest/npm-globals.txt /tmp/
grep -v "npm@" /tmp/npm-globals.txt | grep "+-" | awk '{print $2}' | cut -d@ -f1 | xargs npm install -g
```

---

## PHASE 6 — RESTORE /ETC (SELECTIVE)

```bash
# Network config
sudo rsync -az aayush@100.118.204.125:/mnt/storage/backups/ubuntu-machine/etc/netplan/ /etc/netplan/
sudo netplan apply

# Hosts file
sudo scp aayush@100.118.204.125:/mnt/storage/backups/ubuntu-machine/etc/hosts /etc/hosts

# Systemd system services
sudo rsync -az aayush@100.118.204.125:/mnt/storage/backups/ubuntu-machine/etc/systemd/system/ /etc/systemd/system/
sudo systemctl daemon-reload
```

---

## PHASE 7 — SSH KEYS & DOTFILES

SSH keys restored in Phase 4. Fix permissions:
```bash
chmod 700 ~/.ssh
chmod 600 ~/.ssh/id_* 2>/dev/null || true
chmod 644 ~/.ssh/*.pub 2>/dev/null || true
chmod 600 ~/.ssh/authorized_keys ~/.ssh/config 2>/dev/null || true

# Test
ssh -T git@github.com
ssh -o BatchMode=yes aayush@100.118.204.125 "echo ok"
```

---

## PHASE 8 — CRON JOBS & SERVICES

```bash
# Restore crontab
scp aayush@100.118.204.125:/mnt/storage/backups/ubuntu-machine/manifests/latest/crontab.txt /tmp/
crontab /tmp/crontab.txt
crontab -l

# Setup daily backup cron
bash ~/Desktop/Windows-Desktop/Tech\ or\ Projects/backup/setup-backup-cron.sh

# Reload user services
systemctl --user daemon-reload
```

---

## PHASE 9 — FINAL VALIDATION

```bash
echo "=== SYSTEM ===" && uname -a
echo "=== DISK ===" && df -h / /boot/efi
echo "=== HOME ===" && ls ~/Desktop
echo "=== GIT ===" && ssh -T git@github.com
echo "=== TAILSCALE ===" && tailscale status
echo "=== SNAP ===" && snap list
echo "=== CRON ===" && crontab -l
```

---

## WHAT IS NOT AUTO-RESTORED

| Item | Fix |
|------|-----|
| Browser passwords | Log in again / use password manager |
| Docker containers | Re-run docker-compose in each project |
| GPG keys | Export with: gpg --export-secret-keys > keys.gpg before disaster |
| Second Brain / Obsidian | Lives on HP server — access via Syncthing after login |

---

## DISK LAYOUT REFERENCE

```
/dev/nvme0n1 — 477G NVMe
  nvme0n1p1  200MB  fat32   /boot/efi  <- REUSE (Windows EFI)
  nvme0n1p2   16MB          <- Windows reserved, skip
  nvme0n1p3  406GB  ntfs    <- Windows C: drive, skip
  nvme0n1p4   70GB  ext4    /           <- FORMAT & install Ubuntu here
  nvme0n1p5  780MB          <- Leave alone

/dev/sda — 224G external SSD
  sda2  149GB  /mnt/new-volume
  sda3   75GB  /mnt/backup
```

---
Guide version: 2026-08-12 | Ubuntu 26.04 | Backup: HP server 100.118.204.125
