
#!/bin/bash

set -Eeuo pipefail

# Directorio donde se encuentra este script
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

# Rutas de configuración
ENV_FILE="$SCRIPT_DIR/.env"
HTTP_CONF="/etc/apache2/sites-available/000-default.conf"
HTTPS_TEMPLATE="$SCRIPT_DIR/conf/default-ssl.conf"
HTTPS_CONF="/etc/apache2/sites-available/default-ssl.conf"

# Rutas del certificado
CERT_FILE="/etc/ssl/certs/wordpress.crt"
KEY_FILE="/etc/ssl/private/wordpress.key"

echo "=================================="
echo " Configuración HTTPS de WordPress"
echo "=================================="

# Comprobar permisos de administrador
if [ "$EUID" -ne 0 ]; then
    echo "ERROR: Ejecuta el script con sudo."
    exit 1
fi

# Comprobar archivos necesarios
if [ ! -f "$ENV_FILE" ]; then
    echo "ERROR: No se encuentra el archivo .env"
    exit 1
fi

if [ ! -f "$HTTPS_TEMPLATE" ]; then
    echo "ERROR: No se encuentra conf/default-ssl.conf"
    exit 1
fi

if [ ! -f "$HTTP_CONF" ]; then
    echo "ERROR: No se encuentra la configuración de Apache: $HTTP_CONF"
    exit 1
fi

# Cargar variables de entorno
set -a
source "$ENV_FILE"
set +a

# Comprobar variables necesarias
: "${SERVER_NAME:?Falta SERVER_NAME en .env}"
: "${CERT_ORGANIZATION:?Falta CERT_ORGANIZATION en .env}"

# Comprobar que SERVER_NAME sea una IP IPv4
if ! python3 -c 'import ipaddress, sys; ipaddress.IPv4Address(sys.argv[1])' "$SERVER_NAME" >/dev/null 2>&1; then
    echo "ERROR: SERVER_NAME debe contener una dirección IPv4 válida."
    exit 1
fi

# Comprobar OpenSSL
if ! command -v openssl >/dev/null 2>&1; then
    echo "ERROR: OpenSSL no está instalado."
    exit 1
fi

echo "[1/5] Comprobando certificado..."

# Comprobar si ya existe un certificado válido para SERVER_NAME
CERT_EXISTS=false

if [ -s "$CERT_FILE" ] && [ -s "$KEY_FILE" ]; then
    if openssl x509 -in "$CERT_FILE" -noout -ext subjectAltName 2>/dev/null \
        | grep -Fq "IP Address:$SERVER_NAME" \
        && openssl x509 -in "$CERT_FILE" -checkend 0 -noout >/dev/null 2>&1; then
        CERT_EXISTS=true
    fi
fi

if [ "$CERT_EXISTS" = true ]; then
    echo "Ya existe un certificado válido para $SERVER_NAME."
else
    echo "Generando certificado autofirmado..."

    mkdir -p /etc/ssl/private /etc/ssl/certs

    openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
        -keyout "$KEY_FILE" \
        -out "$CERT_FILE" \
        -subj "/C=ES/O=$CERT_ORGANIZATION/CN=$SERVER_NAME" \
        -addext "subjectAltName=IP:$SERVER_NAME"

    chmod 600 "$KEY_FILE"
    chmod 644 "$CERT_FILE"

    echo "Certificado generado correctamente."
fi

echo "[2/5] Configurando VirtualHost HTTPS..."

# Copiar la plantilla de configuración
cp "$HTTPS_TEMPLATE" "$HTTPS_CONF"

# Sustituir el marcador por la IP elástica
sed -i "s|__SERVER_NAME__|$SERVER_NAME|g" "$HTTPS_CONF"

echo "[3/5] Activando redirección HTTP a HTTPS..."

# Activar la redirección que está comentada en 000-default.conf
if grep -qF '#Redirect permanent / https://PUT_YOUR_SERVER_NAME_HERE/' "$HTTP_CONF"; then
    sed -i "s|#Redirect permanent / https://PUT_YOUR_SERVER_NAME_HERE/|Redirect permanent / https://$SERVER_NAME/|" "$HTTP_CONF"

elif grep -qE '^[[:space:]]*Redirect permanent / https://' "$HTTP_CONF"; then
    # Actualizar la IP si la redirección ya estaba activada
    sed -i -E "s|^[[:space:]]*Redirect permanent / https://[^/]+/|    Redirect permanent / https://$SERVER_NAME/|" "$HTTP_CONF"

else
    echo "ERROR: No se encuentra la línea de redirección en 000-default.conf."
    echo "Añade primero la línea comentada indicada en la práctica."
    exit 1
fi

echo "[4/5] Activando módulo SSL y sitio HTTPS..."

a2enmod ssl
a2ensite default-ssl

echo "[5/5] Comprobando configuración de Apache..."

apache2ctl configtest

echo "Recargando Apache..."
systemctl reload apache2

echo "=================================="
echo " HTTPS configurado correctamente"
echo "=================================="
echo "Servidor: https://$SERVER_NAME/"
echo "Certificado: $CERT_FILE"
echo "Clave privada: $KEY_FILE"

