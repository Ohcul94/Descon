#!/usr/bin/env bash
# ========================================================================
# setup_pm2_and_backups.sh — Configura PM2 con ecosystem.config.js,
# rotación automática de logs (pm2-logrotate) y cron de backup diario.
#
# Uso en Oracle Cloud (como usuario ubuntu):
#   bash ~/Descon/Despliegue/setup_pm2_and_backups.sh
# ========================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
SERVER_DIR="$PROJECT_DIR/Server"

mkdir -p "$SERVER_DIR/logs" "$SERVER_DIR/backups"

echo "[1/4] Instalando y configurando pm2-logrotate..."
pm2 install pm2-logrotate || true
pm2 set pm2-logrotate:max_size 20M
pm2 set pm2-logrotate:retain 7
pm2 set pm2-logrotate:compress true
pm2 set pm2-logrotate:dateFormat YYYY-MM-DD_HH-mm-ss
pm2 set pm2-logrotate:rotateInterval '0 0 * * *'
pm2 set pm2-logrotate:workerInterval 60

echo "[2/4] Iniciando/recargando mmo-server con ecosystem.config.js..."
cd "$SERVER_DIR"
pm2 delete mmo-server 2>/dev/null || true
pm2 start ecosystem.config.js
pm2 save

echo "[3/4] Ejecutando un primer backup de prueba..."
node "$SERVER_DIR/tools/backup_state.js"

echo "[4/4] Registrando cron diario (04:00 AM) para backup automático..."
CRON_CMD="0 4 * * * /usr/bin/env node $SERVER_DIR/tools/backup_state.js >> $SERVER_DIR/logs/backup.log 2>&1"
(crontab -l 2>/dev/null | grep -v "backup_state.js" || true; echo "$CRON_CMD") | crontab -

echo ""
echo "========================================================================"
echo "LISTO: PM2 + pm2-logrotate (20MB / 7 días gz) + backup diario 04:00 AM."
echo "Ver cron: crontab -l"
echo "Ver PM2:  pm2 status"
echo "========================================================================"
