#!/bin/bash
# ============================================================
#  Omnifish - Script de configuración PC (Ubuntu 24.04 LTS)
#  Uso: copiar esta carpeta al pendrive junto con los .deb
#       Ejecutar con: sudo bash instalacion.sh
# ============================================================

set -e  # Detener si hay error grave no controlado
export DEBIAN_FRONTEND=noninteractive

VERDE="\e[32m"
AMARILLO="\e[33m"
ROJO="\e[31m"
CYAN="\e[36m"
NEGRITA="\e[1m"
RESET="\e[0m"

OK="${VERDE}${NEGRITA}[OK]${RESET}"
WARN="${AMARILLO}${NEGRITA}[!]${RESET}"
INFO="${CYAN}${NEGRITA}[*]${RESET}"
ERR="${ROJO}${NEGRITA}[ERROR]${RESET}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOG="$SCRIPT_DIR/instalacion_$(date +%Y%m%d_%H%M%S).log"

log() { echo -e "$1" | tee -a "$LOG"; }
separador() { log "\n${CYAN}══════════════════════════════════════════${RESET}"; }

separador
log "${NEGRITA}  Omnifish — Script de configuración PC (Ubuntu 24.04 LTS)${RESET}"
log "  Log guardado en: $LOG"
separador

# ── VERIFICACIÓN DE PRIVILEGIOS ──────────────────────────────
if [ "$EUID" -ne 0 ]; then
    echo -e "\n${ERR} Este script debe ejecutarse con privilegios de superusuario (root/sudo)."
    echo -e "     Por favor ejecuta: ${CYAN}sudo bash instalacion.sh${RESET}\n"
    exit 1
fi

# ── AUTO-ACTUALIZACIÓN DESDE GITHUB ────────────────────────────
if [ -d "$SCRIPT_DIR/.git" ] && command -v git &>/dev/null; then
    log "\n${INFO} Verificando actualizaciones del repositorio en GitHub..."
    git -C "$SCRIPT_DIR" pull origin main 2>&1 | tee -a "$LOG" || log "${WARN} No se pudo sincronizar con GitHub (se usará la versión local)."
fi

# ── FASE 0: Habilitar Repositorios Ubuntu 24.04 & Dependencias Base ───────
separador
log "\n${INFO} FASE 0: Habilitando repositorios y dependencias del sistema..."

log "  → [1/3] Habilitando repositorios universe y multiverse..."
add-apt-repository universe -y 2>&1 | tee -a "$LOG" >/dev/null || true
add-apt-repository multiverse -y 2>&1 | tee -a "$LOG" >/dev/null || true

log "  → [2/3] Actualizando listas de paquetes de Ubuntu (apt update)... (esto puede demorar unos momentos)"
apt update -y 2>&1 | tee -a "$LOG" | grep --line-buffered -E "Get:|Hit:|Ign:|Err:|Obteniendo|Leyendo" || true

log "  → [3/3] Instalando utilidades base, PyQt6, iproute2, OpenSSH, power-profiles-daemon, dconf-cli, UFW y VLC..."
apt install -y software-properties-common curl wget gpg ca-certificates lsb-release net-tools iproute2 python3-pyqt6 libcanberra-gtk-module libcanberra-gtk3-module vlc power-profiles-daemon dconf-cli ufw openssh-server 2>&1 | tee -a "$LOG" | grep --line-buffered -E "upgraded|installed|removed|Desempaquetando|Configurando|^Err|^E:" || true

log "  → Configurando servicio SSH y permiso en firewall (UFW)..."
if systemctl list-unit-files ssh.service &>/dev/null; then
    systemctl enable --now ssh 2>&1 | tee -a "$LOG" || true
elif systemctl list-unit-files ssh.socket &>/dev/null; then
    systemctl enable --now ssh.socket 2>&1 | tee -a "$LOG" || true
fi
if command -v ufw &>/dev/null; then
    ufw allow ssh 2>&1 | tee -a "$LOG" || true
fi

log "$OK FASE 0 completada."

# ── FASE 1: Re-contra actualización inicial base ───────────────────────────
separador
log "\n${INFO} FASE 1: Re-contra actualizando sistema base..."

log "  → [1/4] Consultando repositorios del sistema (apt update)..."
apt update -y 2>&1 | tee -a "$LOG" | grep --line-buffered -E "Get:|Ign:|Hit:|Err:|Obteniendo|Leyendo" || true

log "  → [2/4] Actualizando todos los paquetes del SO a la última versión disponible (apt full-upgrade)..."
log "        (Por favor espera, este paso puede demorar varios minutos según la conexión e internet)"
apt full-upgrade -y 2>&1 | tee -a "$LOG" | grep --line-buffered -E "upgraded|installed|removed|Desempaquetando|Configurando|^Err" || true

log "  → [3/4] Reparando posibles paquetes no configurados o dependencias rotas (fix-broken)..."
apt --fix-broken install -y 2>&1 | tee -a "$LOG" | tail -3

log "  → [4/4] Verificando estado final de configuración de paquetes (dpkg --configure)..."
dpkg --configure -a 2>&1 | tee -a "$LOG" | tail -3

log "$OK FASE 1 completada."

# ── FASE 2: Instalación de programas desde la carpeta .deb ───────────────────────────
separador
log "\n${INFO} FASE 2: Instalando programas desde la carpeta .deb..."

DEB_DIR="$SCRIPT_DIR/programas"
mkdir -p "$DEB_DIR"

# ── Limpieza de seguridad: eliminar RustDesk (paquete instalado y .deb antiguos) ──
shopt -s nullglob nocaseglob
OLD_RUSTDESK_DEBS=("$DEB_DIR"/*rustdesk*.deb)
shopt -u nullglob nocaseglob
if [ ${#OLD_RUSTDESK_DEBS[@]} -gt 0 ]; then
    log "  ${WARN} Eliminando instaladores antiguos de RustDesk en 'programas/' por política de seguridad..."
    rm -f "${OLD_RUSTDESK_DEBS[@]}"
fi

if dpkg-query -W -f='${Status}' rustdesk 2>/dev/null | grep -q "install ok installed"; then
    log "  ${WARN} RustDesk detectado en el equipo. Desinstalando por política de seguridad..."
    systemctl stop rustdesk 2>/dev/null || true
    systemctl disable rustdesk 2>/dev/null || true
    apt purge -y rustdesk 2>&1 | tee -a "$LOG" | grep --line-buffered -E "removed|Purging|Purgando|^Err" || true
    log "  $OK RustDesk eliminado del sistema."
fi

# ── Migración: limpiar instalación manual previa de Hikvision SADP si existe ──
if [ -d "/opt/hikvision-sadp-gui" ] || { [ -f "/usr/local/bin/sadp-gui" ] && grep -q "/opt/hikvision-sadp-gui" "/usr/local/bin/sadp-gui" 2>/dev/null; }; then
    log "  ${INFO} Limpiando instalación manual previa de Hikvision SADP para migrar al paquete .deb nativo..."
    rm -f /usr/local/bin/sadp-gui /etc/sysctl.d/99-sadp.conf /usr/share/applications/sadp-gui.desktop
    rm -rf /opt/hikvision-sadp-gui
    log "  $OK Restos de la instalación manual previa eliminados."
fi

GITHUB_REPO="mnxx29/omnifish-setup"
RELEASE_URL="https://github.com/$GITHUB_REPO/releases/latest/download"

# ── Resolución automática de la última versión de Hikvision SADP GUI para Ubuntu ──
SADP_REPO="Mnxx29/Hikvision-SADP-GUI-Linux"
SADP_FALLBACK_VER="1.0.5"
SADP_DEB_FILE="hikvision-sadp-gui_${SADP_FALLBACK_VER}_amd64.deb"
SADP_OFFICIAL_URL="https://github.com/$SADP_REPO/releases/download/v${SADP_FALLBACK_VER}/${SADP_DEB_FILE}"
SADP_SHA256_URL="https://github.com/$SADP_REPO/releases/download/v${SADP_FALLBACK_VER}/SHA256SUMS.txt"

log "  → Consultando última versión de Hikvision SADP GUI en GitHub ($SADP_REPO)..."
SADP_RELEASE_JSON=""
if command -v curl &>/dev/null; then
    SADP_RELEASE_JSON=$(curl -fsSL --connect-timeout 10 --max-time 15 "https://api.github.com/repos/$SADP_REPO/releases/latest" 2>/dev/null || true)
elif command -v wget &>/dev/null; then
    SADP_RELEASE_JSON=$(wget -q --timeout=10 -O - "https://api.github.com/repos/$SADP_REPO/releases/latest" 2>/dev/null || true)
fi

if [ -n "$SADP_RELEASE_JSON" ]; then
    DETECTED_SADP_URL=$(printf '%s\n' "$SADP_RELEASE_JSON" | grep -ioE 'https://github\.com/Mnxx29/Hikvision-SADP-GUI-Linux/releases/download/[^"]+/hikvision-sadp-gui_[^"]+_amd64\.deb' | head -n 1 || true)
    if [ -n "$DETECTED_SADP_URL" ]; then
        SADP_OFFICIAL_URL="$DETECTED_SADP_URL"
        SADP_DEB_FILE=$(basename "$DETECTED_SADP_URL")
        SADP_SHA256_URL="${DETECTED_SADP_URL%/*}/SHA256SUMS.txt"
        log "  $OK Última release detectada de Hikvision SADP GUI: $SADP_DEB_FILE"
    else
        log "  ${WARN} No se pudo extraer el paquete .deb desde la API de GitHub. Usando respaldo: $SADP_DEB_FILE"
    fi
else
    shopt -s nullglob
    LOCAL_SADP_DEBS=("$DEB_DIR"/hikvision-sadp-gui_*_amd64.deb)
    shopt -u nullglob
    if [ ${#LOCAL_SADP_DEBS[@]} -gt 0 ]; then
        LATEST_LOCAL_SADP=$(printf '%s\n' "${LOCAL_SADP_DEBS[@]}" | sort -V | tail -n 1)
        if dpkg-deb -I "$LATEST_LOCAL_SADP" &>/dev/null; then
            SADP_DEB_FILE=$(basename "$LATEST_LOCAL_SADP")
            log "  ${INFO} Sin acceso a la API de GitHub. Se usará el paquete local detectado: $SADP_DEB_FILE"
        else
            log "  ${WARN} Sin acceso a la API de GitHub y el paquete local de SADP está dañado. Usando respaldo: $SADP_DEB_FILE"
        fi
    else
        log "  ${WARN} Sin acceso a la API de GitHub. Se intentará descargar la versión de respaldo: $SADP_DEB_FILE"
    fi
fi

# Matriz de paquetes: "archivo.deb|url_primaria|url_respaldo"
PAQUETES=(
    "anydesk_8.0.4-1_amd64.deb|$RELEASE_URL/anydesk_8.0.4-1_amd64.deb|https://download.anydesk.com/linux/anydesk_8.0.4-1_amd64.deb"
    "google-chrome-stable_current_amd64.deb|$RELEASE_URL/google-chrome-stable_current_amd64.deb|https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb"
    "ipscan_3.9.3_amd64.deb|$RELEASE_URL/ipscan_3.9.3_amd64.deb|https://github.com/angryip/ipscan/releases/download/3.9.3/ipscan_3.9.3_amd64.deb"
    "$SADP_DEB_FILE|$SADP_OFFICIAL_URL|$RELEASE_URL/$SADP_DEB_FILE"
    "teamviewer_15.81.2_amd64.deb|$RELEASE_URL/teamviewer_15.81.2_amd64.deb|https://download.teamviewer.com/download/linux/teamviewer_amd64.deb"
)

describir_fuente() {
    local url="$1"
    if [[ "$url" == *"github.com/$SADP_REPO"* ]]; then
        echo "GitHub Release ($SADP_REPO)"
    elif [[ "$url" == *"github.com/$GITHUB_REPO"* ]]; then
        echo "GitHub Release ($GITHUB_REPO)"
    else
        echo "servidor oficial del proveedor"
    fi
}

verificar_sha256_sadp() {
    local deb_path="$1"
    local deb_name
    deb_name=$(basename "$deb_path")
    local sums_content=""

    if command -v curl &>/dev/null; then
        sums_content=$(curl -fsSL --connect-timeout 10 --max-time 15 "$SADP_SHA256_URL" 2>/dev/null || true)
    elif command -v wget &>/dev/null; then
        sums_content=$(wget -q --timeout=10 -O - "$SADP_SHA256_URL" 2>/dev/null || true)
    fi

    if [ -z "$sums_content" ]; then
        return 0
    fi

    local expected_hash
    expected_hash=$(printf '%s\n' "$sums_content" | awk -v f="$deb_name" '$2 == f || $2 == "*"f {print $1; exit}')
    if [ -z "$expected_hash" ]; then
        return 0
    fi

    local actual_hash
    actual_hash=$(sha256sum "$deb_path" | awk '{print $1}')
    if [ "$actual_hash" = "$expected_hash" ]; then
        log "    $OK Integridad SHA256 verificada para $deb_name"
        return 0
    else
        log "    ${ERR} Error de integridad SHA256 para $deb_name (esperado: $expected_hash, obtenido: $actual_hash). Eliminando archivo..."
        rm -f "$deb_path"
        return 1
    fi
}

descargar_deb() {
    local pkg_file="$1"
    local primary_url="$2"
    local fallback_url="$3"
    local dest="$DEB_DIR/$pkg_file"
    local temp_dest="$dest.tmp"

    if [ -f "$dest" ] && dpkg-deb -I "$dest" &>/dev/null; then
        log "  $OK Paquete verificado localmente: $pkg_file"
        return 0
    elif [ -f "$dest" ]; then
        log "  ${WARN} $pkg_file local no es un archivo .deb válido. Eliminando archivo corrupto..."
        rm -f "$dest"
    fi

    log "  ${INFO} Obteniendo $pkg_file... por favor espera..."

    probar_descarga() {
        local url="$1"
        [ -z "$url" ] && return 1
        rm -f "$temp_dest"

        if command -v curl &>/dev/null; then
            curl -fsSL --connect-timeout 15 --retry 2 -o "$temp_dest" "$url" 2>/dev/null || rm -f "$temp_dest"
        fi

        if [ ! -f "$temp_dest" ] && command -v wget &>/dev/null; then
            wget -q --timeout=15 --tries=2 -O "$temp_dest" "$url" 2>/dev/null || rm -f "$temp_dest"
        fi

        if [ -f "$temp_dest" ] && dpkg-deb -I "$temp_dest" &>/dev/null; then
            mv -f "$temp_dest" "$dest"
            return 0
        else
            rm -f "$temp_dest"
            return 1
        fi
    }

    # Intento 1: Fuente primaria
    if [ -n "$primary_url" ]; then
        log "    → Descargando desde $(describir_fuente "$primary_url")..."
        if probar_descarga "$primary_url"; then
            if [ "$pkg_file" != "$SADP_DEB_FILE" ] || verificar_sha256_sadp "$dest"; then
                log "    $OK Descargado con éxito: $pkg_file"
                return 0
            fi
        fi
    fi

    # Intento 2: Fuente de respaldo
    if [ -n "$fallback_url" ]; then
        log "    ${WARN} Fuente primaria no disponible. Intentando $(describir_fuente "$fallback_url")..."
        if probar_descarga "$fallback_url"; then
            if [ "$pkg_file" != "$SADP_DEB_FILE" ] || verificar_sha256_sadp "$dest"; then
                log "    $OK Descargado con éxito desde $(describir_fuente "$fallback_url"): $pkg_file"
                return 0
            fi
        fi
    fi

    log "    ${ERR} No se pudo obtener un paquete .deb válido para: $pkg_file"
    return 1
}

TOTAL_PKGS=${#PAQUETES[@]}
PKG_INDEX=1
log "  → Verificando y descargando paquetes .deb ($TOTAL_PKGS en total)..."
for item in "${PAQUETES[@]}"; do
    IFS='|' read -r pkg_file primary_url fallback_url <<< "$item"
    log "\n  [Verificación $PKG_INDEX/$TOTAL_PKGS] $pkg_file"
    descargar_deb "$pkg_file" "$primary_url" "$fallback_url" || true
    ((PKG_INDEX++))
done

# Si se obtuvo la versión objetivo de Hikvision SADP, eliminar versiones .deb más antiguas en programas/
if [ -f "$DEB_DIR/$SADP_DEB_FILE" ]; then
    shopt -s nullglob
    for old_sadp in "$DEB_DIR"/hikvision-sadp-gui_*_amd64.deb; do
        if [ "$(basename "$old_sadp")" != "$SADP_DEB_FILE" ]; then
            log "  ${INFO} Eliminando versión antigua local de SADP: $(basename "$old_sadp")"
            rm -f "$old_sadp"
        fi
    done
    shopt -u nullglob
fi

shopt -s nullglob
DEBS=("$DEB_DIR"/*.deb)
shopt -u nullglob

if [ ${#DEBS[@]} -eq 0 ]; then
    log "$ERR No hay archivos .deb en la carpeta 'programas/'."
    exit 1
fi

log "\n  Archivos .deb preparados para la instalación:"
for deb in "${DEBS[@]}"; do
    log "    • $(basename "$deb")"
done

log "\n  → Instalando individualmente cada programa .deb para reportar el progreso..."
TOTAL_DEBS=${#DEBS[@]}
CURR_DEB=1

for deb in "${DEBS[@]}"; do
    DEB_NAME=$(basename "$deb")
    log "\n  [$CURR_DEB/$TOTAL_DEBS] Instalando $DEB_NAME..."
    log "        (Instalando paquete, por favor espera...)"
    if apt install -y "$deb" 2>&1 | tee -a "$LOG" | grep --line-buffered -E "upgraded|installed|removed|Desempaquetando|Configurando|^Err" || true; then
        log "  $OK $DEB_NAME instalado correctamente."
    else
        log "  $WARN Hubo una alerta al instalar $DEB_NAME, continuando..."
    fi
    ((CURR_DEB++))
done

log "\n  → Pasada de respaldo: dpkg -i para asegurar el desempaquetado de todos los paquetes"
dpkg -i "${DEBS[@]}" 2>&1 | tee -a "$LOG" | grep --line-buffered -E "^Selecting|^dpkg:|Desempaquetando|Configurando|error|warning" || true

log "\n  → Resolviendo dependencias cruzadas restantes (apt install -fy)..."
apt install -fy 2>&1 | tee -a "$LOG" | grep --line-buffered -E "upgraded|installed|removed|^Err" || true

log "  → Limpieza final post-instalación (fix-broken)..."
apt --fix-broken install -y 2>&1 | tee -a "$LOG" | tail -3

log "$OK FASE 2 completada."

# ── FASE 3: Actualización instantánea 'altiro' de repositorios creados ──────
separador
log "\n${INFO} FASE 3: Actualización instantánea de programas desde sus repositorios oficiales..."

log "  → [1/5] Actualizando lista de repositorios (detectando Chrome, TeamViewer, AnyDesk, etc.)..."
apt update -y 2>&1 | tee -a "$LOG" | grep --line-buffered -E "Get:|Ign:|Hit:|Err:|Obteniendo|Leyendo" || true

log "  → [2/5] Actualizando los programas instalados a la versión más reciente en la nube (apt full-upgrade)..."
log "        (Por favor espera mientras se descargan e instalan las últimas versiones...)"
apt full-upgrade -y 2>&1 | tee -a "$LOG" | grep --line-buffered -E "upgraded|installed|removed|Desempaquetando|Configurando|^Err" || true

log "  → [3/5] Forzando actualización explícita de aplicaciones recién instaladas..."
apt install -y --only-upgrade google-chrome-stable teamviewer anydesk ipscan vlc 2>&1 | tee -a "$LOG" | grep --line-buffered -E "upgraded|installed|removed|^Err" || true

log "  → [4/5] Cierre final y verificación de dependencias (apt install -fy)..."
apt install -fy 2>&1 | tee -a "$LOG" | tail -3
dpkg --configure -a 2>&1 | tee -a "$LOG" | tail -3

log "  → [5/5] Limpiando paquetes obsoletos y archivos temporales (autoremove / clean)..."
apt autoremove -y 2>&1 | tee -a "$LOG" | grep --line-buffered -E "removed|^Err" || true
apt clean 2>&1 | tee -a "$LOG"

log "$OK FASE 3 completada."

# ── FASE 4: Aplicar Tema Oscuro y Modo de Alto Rendimiento (Ubuntu 24.04 LTS) ──
separador
log "\n${INFO} FASE 4: Configurando Tema Oscuro y Modo de Alto Rendimiento..."

log "  → [1/3] Configurando perfil del sistema dconf (Tema Oscuro + Rendimiento por defecto)..."
mkdir -p /etc/dconf/db/local.d
cat << 'EOF' > /etc/dconf/db/local.d/00-omnifish-settings
[org/gnome/desktop/interface]
color-scheme='prefer-dark'
gtk-theme='Yaru-dark'

[org/gnome/desktop/power]
power-profile-daemon-profile='performance'
EOF

if [ ! -f /etc/dconf/profile/user ]; then
    mkdir -p /etc/dconf/profile
    cat << 'EOF' > /etc/dconf/profile/user
user-db:user
system-db:local
EOF
fi

dconf update 2>&1 | tee -a "$LOG" || true

log "  → [2/3] Ajustando perfil de energía con power-profiles-daemon..."
if command -v powerprofilesctl &>/dev/null; then
    systemctl start power-profiles-daemon 2>/dev/null || true
    if powerprofilesctl set performance 2>&1 | tee -a "$LOG"; then
        log "  $OK Modo de Alto Rendimiento (performance) activado correctamente."
    else
        log "  $WARN No se pudo aplicar el perfil 'performance' en este modelo de CPU/controlador. Se mantendrá el perfil predeterminado."
    fi
else
    log "  $WARN Herramienta powerprofilesctl no disponible."
fi

log "  → [3/3] Aplicando tema oscuro a los usuarios del sistema..."
TARGET_USERS=()
if [ -n "$SUDO_USER" ] && [ "$SUDO_USER" != "root" ]; then
    TARGET_USERS+=("$SUDO_USER")
fi

for user_home in /home/*; do
    if [ -d "$user_home" ]; then
        u=$(basename "$user_home")
        if id "$u" &>/dev/null && [[ ! " ${TARGET_USERS[*]} " =~ " ${u} " ]]; then
            TARGET_USERS+=("$u")
        fi
    fi
done

for u in "${TARGET_USERS[@]}"; do
    u_uid=$(id -u "$u" 2>/dev/null || echo "")
    if [ -n "$u_uid" ]; then
        bus_path="/run/user/$u_uid/bus"
        if [ -S "$bus_path" ]; then
            sudo -u "$u" DBUS_SESSION_BUS_ADDRESS="unix:path=$bus_path" gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark' 2>/dev/null || true
            sudo -u "$u" DBUS_SESSION_BUS_ADDRESS="unix:path=$bus_path" gsettings set org.gnome.desktop.interface gtk-theme 'Yaru-dark' 2>/dev/null || true
        fi
        sudo -u "$u" dconf write /org/gnome/desktop/interface/color-scheme "'prefer-dark'" 2>/dev/null || true
        sudo -u "$u" dconf write /org/gnome/desktop/interface/gtk-theme "'Yaru-dark'" 2>/dev/null || true
    fi
done

log "$OK FASE 4 completada: Tema Oscuro y Modo de Alto Rendimiento aplicados."

# ── FASE 5: Desactivar Wayland (Crítico para Ubuntu 24.04 y Soporte Remoto) ───
separador
log "\n${INFO} FASE 5: Desactivando Wayland para asegurar control remoto en Ubuntu 24.04..."

CONF="/etc/gdm3/custom.conf"
log "  → Verificando archivo de configuración de GDM3 ($CONF)..."

if [ ! -f "$CONF" ]; then
    log "$WARN Archivo $CONF no encontrado. ¿GDM3 instalado?"
else
    if grep -E -q "^[[:space:]]*WaylandEnable=false" "$CONF"; then
        log "$OK Wayland ya estaba desactivado."
    else
        log "  → Aplicando desactivación de Wayland en $CONF..."
        if grep -E -q "^[[:space:]]*#[[:space:]]*WaylandEnable=false" "$CONF"; then
            sed -i -E 's/^[[:space:]]*#[[:space:]]*WaylandEnable=false/WaylandEnable=false/' "$CONF"
        elif grep -q "^\[daemon\]" "$CONF"; then
            sed -i '/^\[daemon\]/a WaylandEnable=false' "$CONF"
        else
            echo -e "\n[daemon]\nWaylandEnable=false" >> "$CONF"
        fi

        if grep -E -q "^[[:space:]]*WaylandEnable=false" "$CONF"; then
            log "$OK Wayland desactivado correctamente."
        else
            log "$WARN No se encontró la línea esperada en $CONF."
            log "     Revisar manualmente: sudo nano $CONF"
        fi
    fi
fi

# ── RESUMEN FINAL Y VERIFICACIÓN ──────────────────────────────────────────────
separador
log "\n${NEGRITA}  RESUMEN DE INSTALACIÓN${RESET}"
separador

PROGRAMAS=("anydesk" "teamviewer" "ipscan" "hikvision-sadp-gui" "google-chrome-stable" "vlc" "openssh-server")
NOMBRES=("AnyDesk" "TeamViewer" "Angry IP Scanner" "Hikvision SADP GUI" "Google Chrome" "VLC Media Player" "OpenSSH Server")

for i in "${!PROGRAMAS[@]}"; do
    log "  → Comprobando estado de ${NOMBRES[$i]}..."
    VER=$(dpkg-query -W -f='${Version}' "${PROGRAMAS[$i]}" 2>/dev/null || echo "")
    if [ -n "$VER" ]; then
        log "  $OK ${NOMBRES[$i]} (v$VER) instalado y actualizado"
    else
        log "  $WARN ${NOMBRES[$i]} — verificar manualmente"
    fi
done

PERF_STATUS=$(powerprofilesctl get 2>/dev/null || echo "no disponible")
log "  ${INFO} Perfil de energía actual: $PERF_STATUS"

WAYLAND_STATUS=$(grep "WaylandEnable" /etc/gdm3/custom.conf 2>/dev/null | head -1 || echo "no encontrado")
log "  ${INFO} Estado de Wayland en GDM3: $WAYLAND_STATUS"

SSH_STATUS=$(systemctl is-active ssh 2>/dev/null || systemctl is-active ssh.socket 2>/dev/null || echo "no disponible")
log "  ${INFO} Estado del servicio SSH: $SSH_STATUS"

separador
log "\n${VERDE}${NEGRITA}  ¡Proceso completado con éxito!${RESET}"
log "  Log guardado en: $LOG"
log "\n${WARN} PRÓXIMOS PASOS MANUALES:"
log "  1. Reiniciar el equipo (para aplicar la transición de Wayland a Xorg, Tema Oscuro y Perfil de Rendimiento)"
log "  2. Configurar contraseñas de acceso no atendido en AnyDesk y TeamViewer"
log "  3. Anotar los IDs de conexión en la planilla de inventario"
log "  4. Realizar prueba de conexión remota antes de entregar el equipo"
separador

