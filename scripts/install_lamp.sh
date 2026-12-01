
#!/bin/bash

set -e

# Comprobar que se ejecuta como root
if [ "$EUID" -ne 0 ]; then
    echo "ERROR: Ejecuta el script con sudo."
    exit 1
fi

echo "=================================="
echo " Instalación del servidor LAMP"
echo "=================================="

# Actualizar paquetes
echo "[1/6] Actualizando paquetes..."
apt update
apt upgrade -y

# Instalar Apache
echo "[2/6] Instalando Apache..."
apt install apache2 -y

# Instalar PHP y extensiones
echo "[3/6] Instalando PHP y extensiones..."
apt install php libapache2-mod-php php-mysql php-xml php-mbstring php-curl php-zip php-gd php-intl -y

# Instalar MySQL Server
echo "[4/6] Instalando MySQL Server..."
apt install mysql-server -y

# Copiar configuración de Apache
echo "[5/6] Configurando Apache..."

if [ ! -f "conf/000-default.conf" ]; then
    echo "ERROR: No se encuentra conf/000-default.conf"
    exit 1
fi

cp conf/000-default.conf /etc/apache2/sites-available/000-default.conf

# Activar mod_rewrite
a2enmod rewrite

# Comprobar configuración de Apache
apache2ctl configtest

# Eliminar página predeterminada
rm -f /var/www/html/index.html

# Iniciar y habilitar servicios
echo "[6/6] Activando servicios..."

systemctl enable apache2
systemctl restart apache2

systemctl enable mysql
systemctl restart mysql

echo "=================================="
echo " Instalación LAMP completada"
echo "=================================="

echo "Versiones instaladas:"
apache2 -v
php -v
mysql --version

