#!/bin/bash
set -e

BENCH_DIR="/home/frappe/frappe-bench"

echo "=== CONFIGURING MARIADB CLIENT ==="
printf '[client]\nskip-ssl\n' > "$HOME/.my.cnf"
chmod 600 "$HOME/.my.cnf"

echo "=== WAITING FOR MARIADB ==="
python -c '
import socket, time
while True:
    try:
        s = socket.create_connection(("mariadb", 3306), timeout=3)
        s.close()
        break
    except OSError:
        time.sleep(2)
'

if [ -d "$BENCH_DIR/apps/frappe" ]; then
    echo "=== EXISTING BENCH FOUND ==="
    cd "$BENCH_DIR"
else
    echo "=== CREATING NEW BENCH ==="

    export PATH="${NVM_DIR}/versions/node/v${NODE_VERSION_DEVELOP}/bin/:${PATH}"

    bench init --skip-redis-config-generation "$BENCH_DIR"
    cd "$BENCH_DIR"

    bench set-mariadb-host mariadb
    bench set-redis-cache-host redis://redis:6379
    bench set-redis-queue-host redis://redis:6379
    bench set-redis-socketio-host redis://redis:6379

    sed -i '/redis/d' Procfile
    sed -i '/watch/d' Procfile

    echo "=== GETTING ERPNEXT ==="
    bench get-app erpnext

    echo "=== GETTING HRMS ==="
    bench get-app https://github.com/Harrshhpattell/hrms

    sed -i 's|^web:.*|web: bench serve --host 0.0.0.0 --port 8000|' Procfile

    echo "=== CREATING FRESH SITE ==="
    bench new-site hrms.localhost       --force       --mariadb-root-password 123       --admin-password admin       --no-mariadb-socket

    echo "=== INSTALLING ERPNEXT ==="
    bench --site hrms.localhost install-app erpnext

    echo "=== INSTALLING HRMS ==="
    bench --site hrms.localhost install-app hrms

    bench --site hrms.localhost set-config developer_mode 1
    bench --site hrms.localhost enable-scheduler
    bench --site hrms.localhost clear-cache
    bench use hrms.localhost
fi

echo "=== STARTING HRMS ==="
exec bench start
