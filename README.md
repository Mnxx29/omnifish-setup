# 🚀 Omnifish — Kit de Configuración PC (Ubuntu 24.04 LTS)

Suite de automatización para la instalación, actualización y aprovisionamiento de puestos de trabajo con **Ubuntu 24.04 LTS**. Gestiona la instalación de aplicaciones, ajustes de red, optimizaciones de kernel, deshabilitación de Wayland para soporte remoto y registro de logs en tiempo real.

---

## 💻 Aplicaciones Gestionadas

| Aplicación | Versión / Origen | Categoría |
| :--- | :--- | :--- |
| **AnyDesk** | 8.0.4-1 (`.deb`) | Soporte Remoto |
| **TeamViewer** | 15.81.2 (`.deb`) | Soporte Remoto |
| **Angry IP Scanner** | 3.9.3 (`.deb`) | Diagnóstico de Red |
| **Hikvision SADP GUI** | Última release [`.deb` nativo](https://github.com/Mnxx29/Hikvision-SADP-GUI-Linux/releases) (`v1.0.5+`) | Diagnóstico Cámaras IP |
| **Google Chrome** | Oficial Estable | Navegador Web |
| **VLC Media Player** | Repositorio Oficial `apt` | Reproductor Multimedia |
| **OpenSSH Server** | Repositorio Oficial `apt` | Acceso Remoto SSH |

---

## 🛠️ Estructura del Proyecto

```text
omnifish-setup/
├── instalacion.sh             # Script principal de aprovisionamiento
├── README.md                  # Documentación oficial
└── programas/                 # Depósito local de paquetes .deb (Offline/Pendrive)
```

---

## 📦 Sistema de Descarga y Respaldo Inteligente

El script implementa una estrategia de adquisición de software en tres niveles:
1. **Modo Offline / USB**: Utiliza los paquetes `.deb` presentes en la carpeta `programas/`.
2. **GitHub Releases**: Si falta un paquete local, se descarga desde las [Releases del proyecto](https://github.com/mnxx29/omnifish-setup/releases). En el caso de **Hikvision SADP GUI**, consulta automáticamente la última release en [Mnxx29/Hikvision-SADP-GUI-Linux](https://github.com/Mnxx29/Hikvision-SADP-GUI-Linux/releases) y valida su `SHA256SUMS.txt`.
3. **Servidores Oficiales**: Descarga directa desde los servidores oficiales del proveedor como respaldo final.

---

## 🚀 Modo de Uso

Ejecutar con privilegios de superusuario:

```bash
sudo bash instalacion.sh
```

O mediante clonación directa:

```bash
git clone https://github.com/mnxx29/omnifish-setup.git
cd omnifish-setup
sudo bash instalacion.sh
```

Para abrir **Hikvision SADP GUI** tras la instalación, puedes usar el menú de aplicaciones de Ubuntu o ejecutar como usuario normal:

```bash
sadp-gui
```

---

## 📋 Fases del Aprovisionamiento Automatizado

1. **Sincronización Git**: Auto-actualización del código del script desde el repositorio remoto.
2. **FASE 0 — Dependencias Base y SSH**: Habilitación de repositorios `universe`/`multiverse`, instalación de utilidades clave (`python3-pyqt6`, `iproute2`, `openssh-server`, `power-profiles-daemon`, `dconf-cli`, `ufw`, `vlc`, `curl`, etc.), activación del servicio SSH y permiso `ufw allow ssh`.
3. **FASE 1 — Actualización Base**: Ejecución de `apt update` y `apt full-upgrade` con reporte de progreso en tiempo real.
4. **FASE 2 — Instalación de Programas**: Limpieza preventiva de RustDesk (paquete instalado y `.deb` antiguos), migración de instalaciones manuales previas de SADP y despliegue individualizado de paquetes `.deb` (incluyendo la última versión nativa de **Hikvision SADP GUI**, cuyo instalador configura automáticamente `rp_filter=2` y reglas UFW si el firewall está activo).
5. **FASE 3 — Sincronización Nube**: Actualización inmediata de repositorios agregados y limpieza de temporales.
6. **FASE 4 — Modo de Rendimiento y Tema Oscuro**: Configuración persistente en dconf/gsettings (`color-scheme='prefer-dark'`, `Yaru-dark`) y activación del perfil de energía `performance` vía `power-profiles-daemon`.
7. **FASE 5 — Configuración de Entorno Gráfico**: Deshabilitación de Wayland en `/etc/gdm3/custom.conf` para compatibilidad con herramientas de control remoto.
8. **Resumen y Auditoría**: Generación de archivo `.log` con marca temporal y tabla final de validación.

---

## 📝 Tareas Post-Instalación

- [ ] Reiniciar el equipo para aplicar la transición de Wayland a Xorg, Tema Oscuro y Perfil de Rendimiento.
- [ ] Configurar acceso no atendido en AnyDesk y TeamViewer.
- [ ] Registrar identificadores de conexión remota en el inventario.

