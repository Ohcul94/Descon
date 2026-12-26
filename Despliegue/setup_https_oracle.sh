#!/usr/bin/env bash
# ========================================================================
# setup_https_oracle.sh — Activa HTTPS/WSS automático con Caddy en Oracle Cloud
# Uso:
#   sudo bash ~/Descon/Despliegue/setup_https_oracle.sh play.tudominio.com
#
# Requisitos previos en Oracle Cloud Console (VCN -> Security Lists -> Ingress):
#   - Permitir TCP 80  (0.0.0.0/0) para validación ACME de Let's Encrypt
#   - Permitir TCP 443 (0.0.0.0/0) para HTTPS y WSS
#   - Tener registro DNS tipo A: <dominio> -> 138.2.241.76
# ========================================================================
set -euo pipefail

DOMAIN="${1:-}"
if [ -z "$DOMAIN" ]; then
    echo "Uso: sudo bash $0 <tu-dominio>  (ej: descon.duckdns.org)"
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
ENV_FILE="$PROJECT_DIR/Server/.env"

echo "[1/5] Instalando Caddy (HTTPS/WSS automático con Let's Encrypt)..."
if ! command -v caddy >/dev/null 2>&1; then
    apt-get update -y
    apt-get install -y debian-keyring debian-archive-keyring apt-transport-https curl
    curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/gpg.key' | gpg --dearmor -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg
    curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt' | tee /etc/apt/sources.list.d/caddy-stable.list >/dev/null
    apt-get update -y
    apt-get install -y caddy
else
    echo "Caddy ya está instalado: $(caddy version)"
fi

echo "[2/5] Generando /etc/caddy/Caddyfile para $DOMAIN..."
sed "s/TU_DOMINIO_AQUI/$DOMAIN/g" "$SCRIPT_DIR/Caddyfile" > /etc/caddy/Caddyfile
caddy validate --config /etc/caddy/Caddyfile

echo "[3/5] Abriendo puertos 80 y 443 en el firewall local de Ubuntu..."
if command -v ufw >/dev/null 2>&1 && ufw status | grep -q "Status: active"; then
    ufw allow 80/tcp
    ufw allow 443/tcp
fi
if command -v iptables >/dev/null 2>&1; then
    iptables -C INPUT -p tcp --dport 80 -j ACCEPT 2>/dev/null || iptables -I INPUT 6 -m state --state NEW -p tcp --dport 80 -j ACCEPT
    iptables -C INPUT -p tcp --dport 443 -j ACCEPT 2>/dev/null || iptables -I INPUT 6 -m state --state NEW -p tcp --dport 443 -j ACCEPT
    if command -v netfilter-persistent >/dev/null 2>&1; then
        netfilter-persistent save
    fi
fi

echo "[4/5] Habilitando TRUST_PROXY=true en $ENV_FILE..."
if [ -f "$ENV_FILE" ]; then
    if grep -q '^TRUST_PROXY=' "$ENV_FILE"; then
        sed -i 's/^TRUST_PROXY=.*/TRUST_PROXY=true/' "$ENV_FILE"
    else
        printf '\nTRUST_PROXY=true\n' >> "$ENV_FILE"
    fi
else
    echo "AVISO: $ENV_FILE no existe aún. Recordá agregar TRUST_PROXY=true."
fi

echo "[5/5] Reiniciando Caddy y PM2..."
systemctl enable caddy
systemctl restart caddy
if command -v pm2 >/dev/null 2>&1; then
    sudo -u ubuntu pm2 restart mmo-server || true
fi

echo ""
echo "========================================================================"
echo "LISTO: https://$DOMAIN y wss://$DOMAIN activos."
echo "Probá: curl -I https://$DOMAIN"
echo "========================================================================"
