#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# setup-backup-cron.sh — Install backup as daily cron job
# Runs backup-to-hp.sh every day at 3:00 AM
# ─────────────────────────────────────────────────────────────────────────────

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_SCRIPT="$SCRIPT_DIR/backup-to-hp.sh"
LOG_FILE="/home/aayush/.local/share/backup-hp.log"

chmod +x "$BACKUP_SCRIPT"

# Add cron entry (daily at 3:00 AM)
CRON_LINE="0 3 * * * bash $BACKUP_SCRIPT >> $LOG_FILE 2>&1"

# Check if already installed
if crontab -l 2>/dev/null | grep -qF "$BACKUP_SCRIPT"; then
  echo "Cron job already installed."
else
  (crontab -l 2>/dev/null; echo "$CRON_LINE") | crontab -
  echo "✅ Cron job installed: daily at 3:00 AM"
  echo "   Script: $BACKUP_SCRIPT"
  echo "   Log:    $LOG_FILE"
fi

echo ""
echo "Current crontab:"
crontab -l
