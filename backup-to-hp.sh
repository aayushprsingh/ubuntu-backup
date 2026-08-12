#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# backup-to-hp.sh — Ubuntu → HP Server Backup
# Ubuntu 26.04 (Aayush.Ubuntu) → aayush@100.118.204.125:/mnt/storage/backups/ubuntu-machine
#
# Strategy:
#   1. Package manifest (dpkg + snap + pip + npm globals)
#   2. Home directory rsync (incremental, excludes caches/build artifacts)
#   3. System configs (/etc)
#   4. Boot/partition snapshot
#   5. Timestamp manifest
#
# Run:  bash backup-to-hp.sh
# Root: sudo bash backup-to-hp.sh   (for /etc full read access)
# ─────────────────────────────────────────────────────────────────────────────

set -euo pipefail

HP_HOST="aayush@100.118.204.125"
REMOTE_BASE="/mnt/storage/backups/ubuntu-machine"
LOCAL_TMP="$(mktemp -d /tmp/backup-manifest.XXXXXX)"
DATE="$(date +%Y-%m-%d_%H-%M)"

echo "══════════════════════════════════════════════════════"
echo "  Ubuntu Backup → HP Server   $(date)"
echo "══════════════════════════════════════════════════════"

# ── 0. Ensure remote dirs exist ──────────────────────────────────────────────
echo "[1/6] Preparing remote directories..."
ssh -o BatchMode=yes "$HP_HOST" "
  mkdir -p $REMOTE_BASE/home
  mkdir -p $REMOTE_BASE/etc
  mkdir -p $REMOTE_BASE/manifests
"

# ── 1. Package manifests ─────────────────────────────────────────────────────
echo "[2/6] Exporting package manifests..."

dpkg --get-selections > "$LOCAL_TMP/dpkg-selections.txt"

if command -v snap &>/dev/null; then
  snap list 2>/dev/null | tail -n +2 | awk '{print $1}' > "$LOCAL_TMP/snap-list.txt"
fi

if command -v pip3 &>/dev/null; then
  pip3 list --format=freeze 2>/dev/null > "$LOCAL_TMP/pip-requirements.txt" || true
fi

if command -v npm &>/dev/null; then
  npm list -g --depth=0 2>/dev/null > "$LOCAL_TMP/npm-globals.txt" || true
fi

cp /etc/apt/sources.list "$LOCAL_TMP/apt-sources.list" 2>/dev/null || true
ls /etc/apt/sources.list.d/ > "$LOCAL_TMP/apt-sources-list.d.txt" 2>/dev/null || true
crontab -l > "$LOCAL_TMP/crontab.txt" 2>/dev/null || echo "no crontab" > "$LOCAL_TMP/crontab.txt"
timedatectl show > "$LOCAL_TMP/timezone.txt" 2>/dev/null || true
locale > "$LOCAL_TMP/locale.txt" 2>/dev/null || true
cp ~/.ssh/*.pub "$LOCAL_TMP/" 2>/dev/null || true
systemctl --user list-units --type=service --all 2>/dev/null > "$LOCAL_TMP/systemd-user-services.txt" || true

echo "Backup: $DATE | host: $(hostname) | Ubuntu $(lsb_release -rs 2>/dev/null)" > "$LOCAL_TMP/manifest.txt"
df -h >> "$LOCAL_TMP/manifest.txt"

rsync -az --info=progress2 "$LOCAL_TMP/" "$HP_HOST:$REMOTE_BASE/manifests/$DATE/"

# ── 2. Home directory (incremental rsync) ────────────────────────────────────
echo "[3/6] Syncing home directory (incremental)..."
rsync -az \
  --info=progress2 \
  --delete \
  --delete-excluded \
  --exclude=".cache/**" \
  --exclude=".local/share/Trash/**" \
  --exclude=".local/share/baloo/**" \
  --exclude=".thumbnails/**" \
  --exclude="snap/**/common/.cache/**" \
  --exclude="snap/**/common/logs/**" \
  --exclude=".bun/cache/**" \
  --exclude=".npm/_logs/**" \
  --exclude="*.pyc" \
  --exclude="__pycache__/**" \
  --exclude=".venv/**" \
  --exclude="node_modules/**" \
  --exclude=".cargo/registry/**" \
  --exclude=".rustup/toolchains/**" \
  --exclude=".mozilla/firefox/**/cache2/**" \
  /home/aayush/ \
  "$HP_HOST:$REMOTE_BASE/home/"
echo "  Home sync done."

# ── 3. /etc system config ─────────────────────────────────────────────────────
echo "[4/6] Syncing /etc (system configs)..."
sudo rsync -az \
  --info=progress2 \
  --exclude="/etc/shadow" \
  --exclude="/etc/gshadow" \
  --exclude="/etc/passwd-" \
  --exclude="/etc/group-" \
  /etc/ \
  "$HP_HOST:$REMOTE_BASE/etc/"
echo "  /etc sync done."

# ── 4. Boot/EFI info snapshot ────────────────────────────────────────────────
echo "[5/6] Snapshotting boot config..."
EFI_TMP="$LOCAL_TMP/boot-info"
mkdir -p "$EFI_TMP"
sudo fdisk -l /dev/nvme0n1 > "$EFI_TMP/partition-table.txt" 2>/dev/null || true
sudo blkid > "$EFI_TMP/blkid.txt" 2>/dev/null || true
sudo cat /etc/fstab > "$EFI_TMP/fstab.txt" 2>/dev/null || true
rsync -az "$EFI_TMP/" "$HP_HOST:$REMOTE_BASE/manifests/$DATE/boot/"

# ── 5. Create latest symlink on HP ───────────────────────────────────────────
echo "[6/6] Updating 'latest' pointer..."
ssh -o BatchMode=yes "$HP_HOST" "
  cd $REMOTE_BASE/manifests
  ln -sfn $DATE latest
  echo '$DATE' > $REMOTE_BASE/LAST_BACKUP_DATE
"

rm -rf "$LOCAL_TMP"
echo ""
echo "✅ Backup complete: $DATE"
echo "   Remote: $HP_HOST:$REMOTE_BASE"
echo "   Manifests: $REMOTE_BASE/manifests/$DATE"
echo "   Home:      $REMOTE_BASE/home/"
