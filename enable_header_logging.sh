#!/bin/bash

# ==========================================
# Nginx Header Logging Enabler
# ==========================================
# This script modifies /etc/nginx/nginx.conf to:
# 1. Define a new log format that captures request headers.
# 2. Update the global access_log to use this format.
#
# Since your 'default' site config does not specify an access_log,
# it will inherit these changes automatically.
# ==========================================

NGINX_CONF="/etc/nginx/nginx.conf"
BACKUP_CONF="/etc/nginx/nginx.conf.bak.$(date +%F_%H-%M-%S)"
FORMAT_NAME="client_headers"

# 1. Safety Checks
# ----------------
if [ "$EUID" -ne 0 ]; then
  echo "❌ Error: Please run this script as root (sudo)."
  exit 1
fi

if [ ! -f "$NGINX_CONF" ]; then
  echo "❌ Error: $NGINX_CONF not found."
  exit 1
fi

# 2. Backup Existing Config
# -------------------------
cp "$NGINX_CONF" "$BACKUP_CONF"
echo "✅ Backup created at: $BACKUP_CONF"

# 3. Inject the New Log Format
# ----------------------------
# We define the format to include standard info plus Authorization, Cookies, and Custom Headers.
# We insert this right before the '## Logging Settings ##' block for cleanliness.

NEW_FORMAT="    log_format $FORMAT_NAME '\$remote_addr - \$remote_user [\$time_local] \"\$request\" '\n                      '\$status \$body_bytes_sent \"\$http_referer\" '\n                      '\"\$http_user_agent\" HEADERS: \"\$http_authorization\" \"\$http_cookie\" \"\$http_my_custom_header\"';"

if grep -q "log_format $FORMAT_NAME" "$NGINX_CONF"; then
    echo "ℹ️  Log format '$FORMAT_NAME' already exists. Skipping insertion."
else
    # Use sed to insert the format before the logging section
    sed -i "/## Logging Settings ##/i $NEW_FORMAT\n" "$NGINX_CONF"
    echo "✅ Log format '$FORMAT_NAME' inserted into http block."
fi

# 4. Update the Access Log Directive
# ----------------------------------
# We search for the standard access_log line and append our format name.

if grep -q "access_log /var/log/nginx/access.log;" "$NGINX_CONF"; then
    sed -i "s|access_log /var/log/nginx/access.log;|access_log /var/log/nginx/access.log $FORMAT_NAME;|" "$NGINX_CONF"
    echo "✅ Global access_log updated to use '$FORMAT_NAME'."
elif grep -q "access_log /var/log/nginx/access.log $FORMAT_NAME;" "$NGINX_CONF"; then
    echo "ℹ️  Access log is already using '$FORMAT_NAME'."
else
    echo "⚠️  Warning: Could not find standard 'access_log' directive. Please check manually."
fi

# 5. Verify and Reload
# --------------------
echo "--- Verifying Nginx Configuration ---"
nginx -t

if [ $? -eq 0 ]; then
    echo "--- Reloading Nginx ---"
    systemctl reload nginx
    echo "🎉 Success! Headers are now being logged to /var/log/nginx/access.log"
    echo "   Test it with: curl -H \"My-Custom-Header: Hello\" http://localhost"
else
    echo "❌ Configuration test failed! Restoring backup..."
    cp "$BACKUP_CONF" "$NGINX_CONF"
    echo "✅ Backup restored. Please check error messages above."
    exit 1
fi
