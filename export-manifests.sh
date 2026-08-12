#!/usr/bin/env bash
# export-manifests.sh
# Exports package lists to ~/.backup-manifests/ before each Deja Dup backup
# Deja Dup picks this up automatically as part of home backup

set -euo pipefail
DIR="$HOME/.backup-manifests"
mkdir -p "$DIR"
DATE="$(date +%Y-%m-%d_%H-%M)"

echo "Exporting manifests → $DIR"

# dpkg package list
dpkg --get-selections > "$DIR/dpkg-selections.txt"

# snap list
snap list 2>/dev/null | tail -n +2 | awk '{print $1}' > "$DIR/snap-list.txt"

# pip packages
pip3 list --format=freeze 2>/dev/null > "$DIR/pip-requirements.txt" || true

# npm globals
npm list -g --depth=0 2>/dev/null > "$DIR/npm-globals.txt" || true

# crontab
crontab -l > "$DIR/crontab.txt" 2>/dev/null || echo "no crontab" > "$DIR/crontab.txt"

# systemd user services
systemctl --user list-units --type=service --all 2>/dev/null > "$DIR/systemd-user-services.txt" || true

# disk layout
lsblk > "$DIR/disk-layout.txt"
cat /etc/fstab > "$DIR/fstab.txt" 2>/dev/null || true

# apt sources
cp /etc/apt/sources.list "$DIR/apt-sources.list" 2>/dev/null || true

# last updated timestamp
echo "Updated: $DATE | $(hostname)" > "$DIR/README.txt"

echo "Done. Manifests saved to $DIR"
echo "Deja Dup will include these in its next home backup automatically."
