#!/bin/bash

# ==========================================
# Nginx Header Logging Enabler (Fixed Version)
# ==========================================

NGINX_CONF="/etc/nginx/nginx.conf"
BACKUP_CONF="/etc/nginx/nginx.conf.bak.$(date +%F_%H-%M-%S)"
FORMAT_NAME="client_headers"

# 1. Safety Checks
if [ "$EUID" -ne 0 ]; then
  echo "Error: Please run this script as root (sudo)."
  exit 1
fi

if [ ! -f "$NGINX_CONF" ]; then
  echo "Error: $NGINX_CONF not found."
  exit 1
fi

# 2. Backup Existing Config
cp "$NGINX_CONF" "$BACKUP_CONF"
echo "Backup created at: $BACKUP_CONF"

# 3. Define the New Format
NEW_FORMAT="    log_format $FORMAT_NAME '\$remote_addr - \$remote_user [\$time_local] \"\$request\" \$status \$body_bytes_sent \"\$http_referer\" \"\$http_user_agent\" HEADERS: \"\$http_authorization\" \"\$http_cookie\" \"\$http_my_custom_header\"';"

# 4. Apply Changes
if grep -q "log_format $FORMAT_NAME" "$NGINX_CONF"; then
    echo "Log format '$FORMAT_NAME' already exists."
else
    # We look for 'access_log /var/log/nginx/access.log;' regardless of leading whitespace
    # and insert the new format on the line before it.
    sed -i "s|.*access_log /var/log/nginx/access.log;|$NEW_FORMAT\n&|" "$NGINX_CONF"
    
    # Check if insertion worked
    if grep -q "log_format $FORMAT_NAME" "$NGINX_CONF"; then
         echo "Log format inserted successfully."
    else
         echo "Error: Could not insert log format. Is the access_log line commented out or different?"
         # Restore and exit to prevent breaking config
         cp "$BACKUP_CONF" "$NGINX_CONF"
         exit 1
    fi
fi

# 5. Enable the Format
if grep -q "access_log /var/log/nginx/access.log;" "$NGINX_CONF"; then
    sed -i "s|access_log /var/log/nginx/access.log;|access_log /var/log/nginx/access.log $FORMAT_NAME;|" "$NGINX_CONF"
    echo "Global access_log updated to use '$FORMAT_NAME'."
elif grep -q "access_log /var/log/nginx/access.log $FORMAT_NAME;" "$NGINX_CONF"; then
    echo "Access log is already using '$FORMAT_NAME'."
fi

# 6. Verify and Reload
echo "--- Verifying Nginx Configuration ---"
nginx -t

if [ $? -eq 0 ]; then
    echo "--- Reloading Nginx ---"
    systemctl reload nginx
    echo "Success! Check logs at /var/log/nginx/access.log"
else
    echo "Configuration test failed! Restoring backup..."
    cp "$BACKUP_CONF" "$NGINX_CONF"
    echo "Backup restored."
    exit 1
fi