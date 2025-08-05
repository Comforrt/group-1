#!/bin/bash

# Ubuntu-specific configuration
BACKUP_SRC="$HOME/myproject"
BACKUP_DEST="/tmp/myproject_backup"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
BACKUP_FILE="myproject_$TIMESTAMP.tar.gz"
CLOUD_USER="backupuser"
CLOUD_IP="102.213.214.61"
CLOUD_DIR="/home/$CLOUD_USER/backups"
LOG_FILE="$HOME/myproject/logs/backup.log"
EMAIL="comfort@comfort-VirtualBox"

#Ubuntu-specific dependencies check
REQUIRED_PKGS=("rysnc" "mailutils" "postfix" "tar")
for pkg in "${REQUIRED_PKGS[@]}"; 
do
  if ! dpkg -l | grep -q "^ii $pkg "; 
  then
      echo "ERROR: $pkg not installed. Run: sudo apt install $pkg" | tee -a "$LOG_FILE"
      sudo  apt install rsync
      exit 0
  fi
done

#Initialize logging( Ubuntu-specific syslog compatible)
exec > >(logger -t backup_script -s 2>>"$LOG_FILE")
exec 2>>"$LOG_FILE"
echo "=== Backup started at $(date) ===" | tee -a "$LOG_FILE"

#Create necessary directories
mkdir -p "BACKUP_DEST" "$HOME/myproject/logs" "$HOME/myproject/docs"

#Ubuntu-specific temp file cleanup
trap 'rm -f "$BACKUP_DEST"/*.tmp; echo "=== Backup interrupted at $(date) ===" | tee -a "$LOG_FILE"; exit 2' INT TERM

#Funtion to send error email 
send_error_email() {
   local error_msg="$1"
   echo "ERROR: $error_msg" | tee -a "$LOF_FILE"
  {
    echo "Subject: Backup Failure Alert"
    echo "From: Ubuntu Backup System <backup@$(hostname)>"
    echo "To: $EMAIL"
    echo ""
    echo "Backup failed at $(date)"
    echo "Error: $error_msg"
    echo ""
    echo "Check logs: $LOGS_FILE"
} | /usr/sbin/sendmail -t
exit 1
}

#Funtion to create backup
create_backup() {
    echo "Creating backup of $BACKUP_SRC..." | tee -a "$LOG_FILE"

   if ! tar -czf "BACKUP_DEST/$BACKUP_FILE" --warning=none --checkpoint=100 --checkpoint-action=echo="#%u: %T" -C "$BACKUP_SRC" . 2>>"$LOG_FILE";
    then
       send_error_email "Failed to create tar archive"
   fi
  
   local backup_size=$(du -h "$BACKUP_DEST/$BACKUP_FILE" | cut -f1)
   echo "Backup created: $BACKUP_DEST/$BACKUP_FILE ($backup_size)" | tee -a "$LOG_FILE"
}

#Funtion to sync to cloud 
sync_to_cloud() {
    echo "Syncing to cloud server..." | tee -a "$LOG_FILE"
    if ! rsync -avz --progress -e "ssh -o StrictHostKeyChecking=no" "$BACKUP_DEST/$BACKUP_FILE"
"$CLOUD_USER@$CLOUD_IP:$CLOUD_DIR/" 2>>"$LOG_FILE"; 
     then
send_error_email "Failed to sync to cloud"
    fi
echo "Cloud sync successful" | tee -a "$LOG_FILE"
}

#Funtion to clean up old backups
cleanup_backups() {
    echo "Cleaning up backups older than 7 days..." | tee -a "$LOG_FILE"

#Local cleanup
    find "$BACKUP_DEST" -name "myproject_*.tar.gz" -mtime +7 -delete

#Remote cleanup
    if ! ssh "$CLOUD_USER@$CLOUD_IP" "find $CLOUD_DIR -name 'myproject_*.tar.gz' -mtime +7 -delete";
then
    send_error_email "Failed to clean up remote backups"
    fi
   echo "Cleanup completed" | tee -a "$LOG_FILE"
}

#Main execution
create_backup
sync_to_cloud
cleanup_backups

echo "=== Backup completed successfully at $(date) ===" | tee -a "$LOG_FILE"
exit 0
