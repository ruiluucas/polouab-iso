#!/bin/bash
# polouab-provision.sh - configura uma instalacao Lubuntu para o Polo UAB.
# Escopo: admin polouab persiste; /home/guest zera a cada boot; sshd ativo;
# desligamento automatico 23:00. Idempotente: pode rodar de novo sem quebrar.
set -uo pipefail

# postinst de pacotes usa mktemp: TMPDIR herdado e inexistente quebra a instalacao
export TMPDIR=/tmp

HOSTNAME_DEFAULT="${HOSTNAME_DEFAULT:-polouab-lab}"
ADMIN_USER="${ADMIN_USER:-polouab}"
ADMIN_PASS="${ADMIN_PASS:-232012}"
GUEST_USER="${GUEST_USER:-guest}"
GUEST_TMPFS_SIZE="${GUEST_TMPFS_SIZE:-2G}"
SHUTDOWN_HHMM="${SHUTDOWN_HHMM:-23:00}"
WARN_HHMM="${WARN_HHMM:-22:55}"
DESKTOP_SESSION="${POLOUAB_DESKTOP_SESSION:-}"   # nao herda a do shell; vazio = detecta
DEB_DIR="${DEB_DIR:-/var/cache/polouab-debs}"

log() { echo "[polouab] $*"; }

# ---------------------------------------------------------------- 1. openssh-server
export DEBIAN_FRONTEND=noninteractive
APT_OPTS="${APT_OPTS:--o APT::Sandbox::User=root}"

if [ -d "$DEB_DIR" ] && ls "$DEB_DIR"/*.deb >/dev/null 2>&1; then
    log "instalando pacotes locais (openssh-server, google-chrome)"
    apt-get $APT_OPTS install -y --no-install-recommends "$DEB_DIR"/*.deb \
        || dpkg -i "$DEB_DIR"/*.deb || log "AVISO: falha ao instalar openssh-server local"
else
    log "instalando openssh-server via repositorio"
    apt-get $APT_OPTS update -qq || true
    apt-get $APT_OPTS install -y --no-install-recommends openssh-server \
        || log "AVISO: falha ao instalar openssh-server"
fi
apt-get $APT_OPTS install -y --no-install-recommends sudo passwd >/dev/null 2>&1 || true
# conclui configuracao pendente (conffiles, ex.: /etc/ssh/sshd_config)
dpkg --configure -a >/dev/null 2>&1 || true

# ---------------------------------------------------------------- 2. usuarios
if ! id "$ADMIN_USER" >/dev/null 2>&1; then
    useradd -m -c "Administrador Polo UAB" -s /bin/bash \
        -G sudo,adm,cdrom,dip,plugdev,video,audio,lp "$ADMIN_USER"
    log "usuario $ADMIN_USER criado"
fi
echo "$ADMIN_USER:$ADMIN_PASS" | chpasswd
usermod -U "$ADMIN_USER" >/dev/null 2>&1 || true
# senha do root apenas para recuperacao no console; SSH segue PermitRootLogin no
echo "root:$ADMIN_PASS" | chpasswd 2>/dev/null || true

if ! id "$GUEST_USER" >/dev/null 2>&1; then
    useradd -m -c "Visitante (dados apagados ao desligar)" -s /bin/bash \
        -G cdrom,dip,plugdev,video,audio,lp "$GUEST_USER"
    log "usuario $GUEST_USER criado"
fi
# guest: NENHUMA senha utilizavel (autologin grafico funciona; senha/login remoto, nao)
passwd -d "$GUEST_USER" >/dev/null 2>&1 || true
passwd -l "$GUEST_USER" >/dev/null 2>&1 || true

cat > /etc/sudoers.d/90-polouab <<EOF
$ADMIN_USER ALL=(ALL:ALL) ALL
EOF
chmod 0440 /etc/sudoers.d/90-polouab

# ---------------------------------------------------------------- 3. autologin do guest
if [ -z "$DESKTOP_SESSION" ]; then
    for cand in /usr/share/xsessions/Lubuntu.desktop /usr/share/xsessions/lubuntu.desktop \
                /usr/share/xsessions/LXQt.desktop /usr/share/xsessions/lxqt.desktop \
                /usr/share/wayland-sessions/lubuntu.desktop /usr/share/wayland-sessions/lxqt.desktop; do
        [ -f "$cand" ] && DESKTOP_SESSION="$(basename "$cand" .desktop)" && break
    done
fi
DESKTOP_SESSION="${DESKTOP_SESSION:-Lubuntu}"
log "sessao desktop para autologin: $DESKTOP_SESSION"

DM=none
if [ -x /usr/bin/sddm ] || dpkg -l sddm 2>/dev/null | grep -q '^ii'; then
    DM=sddm
    install -d /etc/sddm.conf.d
    cat > /etc/sddm.conf.d/zz-polouab-autologin.conf <<EOF
[Autologin]
User=$GUEST_USER
Session=$DESKTOP_SESSION
Relogin=true

[General]
Numlock=on
HaltCommand=/usr/bin/systemctl poweroff
RebootCommand=/usr/bin/systemctl reboot
EOF
elif [ -x /usr/sbin/lightdm ] || dpkg -l lightdm 2>/dev/null | grep -q '^ii'; then
    DM=lightdm
    install -d /etc/lightdm/lightdm.conf.d
    cat > /etc/lightdm/lightdm.conf.d/60-polouab-autologin.conf <<EOF
[Seat:*]
autologin-user=$GUEST_USER
autologin-user-timeout=0
autologin-session=$DESKTOP_SESSION
user-session=$DESKTOP_SESSION
EOF
    # lightdm exige grupo nopasswdlogin para nao pedir senha
    getent group nopasswdlogin >/dev/null || groupadd -r nopasswdlogin
    usermod -aG nopasswdlogin "$GUEST_USER"
fi
log "display manager detectado: $DM"

# ---------------------------------------------------------------- 4. /home/guest efemero (tmpfs)
cat > /usr/local/sbin/guest-home-reset <<EOF
#!/bin/bash
# Monta /home/guest em tmpfs e popula do /etc/skel.
# Dados do visitante somem a cada boot/reinicio, sem tocar no disco.
set -u
G="$GUEST_USER"
getent passwd "\$G" >/dev/null || exit 0
if ! mountpoint -q /home/\$G; then
    mount -t tmpfs -o "rw,nosuid,nodev,noatime,size=$GUEST_TMPFS_SIZE,mode=0700" tmpfs /home/\$G \\
        || { echo "falha ao montar tmpfs de /home/\$G" >&2; exit 1; }
fi
chown "\$G:\$G" /home/\$G
chmod 0700 /home/\$G
if [ -d /etc/skel ]; then
    cp -an /etc/skel/. /home/\$G/ 2>/dev/null || true
    chown -R "\$G:\$G" /home/\$G 2>/dev/null || true
fi
exit 0
EOF
chmod 0755 /usr/local/sbin/guest-home-reset

cat > /etc/systemd/system/guest-home-reset.service <<'EOF'
[Unit]
Description=Prepara /home/guest limpo (tmpfs) antes do login
DefaultDependencies=no
After=local-fs.target
Before=systemd-user-sessions.service display-manager.service sddm.service lightdm.service
[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/local/sbin/guest-home-reset
[Install]
WantedBy=multi-user.target
EOF

# o Calamares regrava /etc/fstab no destino: quem monta o tmpfs e a unit acima
if grep -qE '^[^#]*[[:space:]]/home/'"$GUEST_USER"'[[:space:]]' /etc/fstab 2>/dev/null; then
    sed -i "\|^[^#]*[[:space:]]/home/$GUEST_USER[[:space:]]|d" /etc/fstab
    log "fstab: linha antiga de /home/$GUEST_USER removida"
fi

# ---------------------------------------------------------------- 5. desligamento 23:00
cat > /etc/systemd/system/polouab-shutdown-warn.service <<EOF
[Unit]
Description=Avisa que o computador sera desligado
[Service]
Type=oneshot
ExecStart=/usr/bin/wall "AVISO: este computador sera desligado as $SHUTDOWN_HHMM. Salve seu trabalho."
EOF

cat > /etc/systemd/system/polouab-shutdown-warn.timer <<EOF
[Unit]
Description=Aviso 5 minutos antes do desligamento
[Timer]
OnCalendar=*-*-* $WARN_HHMM:00
Persistent=false
Unit=polouab-shutdown-warn.service
[Install]
WantedBy=timers.target
EOF

# guard: se o relogio estiver implausivel (CMOS zerada => ano 2009), NAO desliga.
# Um salto de relogio dispara timer de calendario (Persistent ou nao) — e' isso que
# faz a maquina com CMOS morta desligar "ao abrir o desktop": o 23:00 de 2009 e' passado.
cat > /usr/local/sbin/polouab-shutdown-guard <<'GEOF'
#!/bin/sh
Y=$(date +%Y)
if [ "$Y" -lt 2020 ]; then
    logger -t polouab "desligamento 23:00 IGNORADO: relogio invalido ($(date))"
    exit 0
fi
exec /usr/sbin/shutdown -h now "Desligamento automatico (23:00)"
GEOF
chmod 0755 /usr/local/sbin/polouab-shutdown-guard
cat > /etc/systemd/system/polouab-shutdown.service <<EOF
[Unit]
Description=Desliga o computador no horario programado
[Service]
Type=oneshot
ExecStart=/usr/local/sbin/polouab-shutdown-guard
TimeoutStartSec=90
EOF

cat > /etc/systemd/system/polouab-shutdown.timer <<EOF
[Unit]
Description=Desliga o computador todos os dias as $SHUTDOWN_HHMM
[Timer]
OnCalendar=*-*-* $SHUTDOWN_HHMM:00
Persistent=false
Unit=polouab-shutdown.service
[Install]
WantedBy=timers.target
EOF
# espera o primeiro sync de hora antes dos timers dispararem (evita disparo com relogio errado)
if dpkg -l chrony 2>/dev/null | grep -q '^ii'; then
    systemctl enable chrony-wait.service >/dev/null 2>&1 || true
fi

# ---------------------------------------------------------------- 6. ssh
# garante o sshd_config base (se o pacote ficou half-configured)
if [ ! -f /etc/ssh/sshd_config ] && [ -f /usr/share/openssh/sshd_config ]; then
    cp /usr/share/openssh/sshd_config /etc/ssh/sshd_config
    log "sshd_config base copiado de /usr/share/openssh"
    dpkg --configure -a >/dev/null 2>&1 || true
fi
install -d /etc/ssh/sshd_config.d
cat > /etc/ssh/sshd_config.d/01-polouab.conf <<EOF
rm -f /etc/ssh/sshd_config.d/99-polouab.conf 2>/dev/null || true
# Polo UAB: sem login root, sem senha vazia
PermitRootLogin no
PasswordAuthentication yes
PermitEmptyPasswords no
KbdInteractiveAuthentication no
X11Forwarding no
AllowUsers $ADMIN_USER
EOF

# chaves de host unicas por maquina (a imagem e clonada para varias)
cat > /usr/local/sbin/polouab-ssh-hostkeys <<'EOF'
#!/bin/bash
# Regenera as chaves de host quando ainda sao as da imagem clonada.
set -u
MARK=/var/lib/polouab-hostkeys-done
[ -f "$MARK" ] && exit 0
rm -f /etc/ssh/ssh_host_*
ssh-keygen -A || exit 1
touch "$MARK"
exit 0
EOF
chmod 0755 /usr/local/sbin/polouab-ssh-hostkeys

cat > /etc/systemd/system/polouab-ssh-hostkeys.service <<'EOF'
[Unit]
Description=Gera chaves de host SSH unicas da maquina
Before=ssh.service ssh.socket ssh@.service sshd-keygen.service
[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/local/sbin/polouab-ssh-hostkeys
[Install]
WantedBy=multi-user.target
EOF

# ---------------------------------------------------------------- 6b. teclado ABNT2
mkdir -p /etc/X11/xorg.conf.d
# /etc/vconsole.conf e symlink para /etc/default/keyboard: um arquivo so
cat > /etc/default/keyboard <<'EOF'
XKBMODEL="pc105"
XKBLAYOUT="br"
XKBVARIANT="abnt2"
XKBOPTIONS=""
KEYMAP=br-abnt2
EOF
cat > /etc/X11/xorg.conf.d/00-keyboard.conf <<'EOF'
Section "InputClass"
        Identifier "system-keyboard"
        MatchIsKeyboard "on"
        Option "XkbLayout" "br"
        Option "XkbVariant" "abnt2"
        Option "XkbModel" "pc105"
EndSection
EOF
log "teclado configurado: br/abnt2"

# ---------------------------------------------------------------- 6c. guest pode desligar/reiniciar
if [ -d /etc/polkit-1/rules.d ]; then
    cat > /etc/polkit-1/rules.d/49-polouab-guest.rules <<EOF
// Polo UAB: visitante pode desligar/reiniciar sem senha
polkit.addRule(function(action, subject) {
    if (subject.user == "$GUEST_USER" &&
        (action.id == "org.freedesktop.login1.power-off" ||
         action.id == "org.freedesktop.login1.power-off-multiple-sessions" ||
         action.id == "org.freedesktop.login1.reboot" ||
         action.id == "org.freedesktop.login1.reboot-multiple-sessions")) {
        return polkit.Result.YES;
    }
});
EOF
    log "polkit: $GUEST_USER pode desligar/reiniciar"
fi

# ---------------------------------------------------------------- 6e. apps do guest
# Chrome como navegador padrao; Firefox (snap) sai no primeiro boot.
for a in text/html x-scheme-handler/http x-scheme-handler/https x-scheme-handler/about \
         x-scheme-handler/unknown application/xhtml+xml; do
    printf '%s=google-chrome.desktop\n' "$a"
done > /tmp/mimeapps.body

mkdir -p /etc/xdg /etc/skel/.config
{ echo "[Default Applications]"; cat /tmp/mimeapps.body; } > /etc/xdg/mimeapps.list
{ echo "[Default Applications]"; cat /tmp/mimeapps.body; } > /etc/skel/.config/mimeapps.list
rm -f /tmp/mimeapps.body

# usuarios ja criados: aplica o padrao tambem nos homes existentes
for h in "/home/$ADMIN_USER" "/home/$GUEST_USER"; do
    if [ -d "$h" ]; then
        install -d -o "$(basename "$h")" -g "$(basename "$h")" "$h/.config"
        cp -f /etc/skel/.config/mimeapps.list "$h/.config/mimeapps.list" 2>/dev/null || true
        chown "$(basename "$h"):$(basename "$h")" "$h/.config/mimeapps.list" 2>/dev/null || true
    fi
done

if [ -x /usr/bin/google-chrome ]; then
    update-alternatives --set x-www-browser /usr/bin/google-chrome >/dev/null 2>&1 || true
    update-alternatives --set gnome-www-browser /usr/bin/google-chrome >/dev/null 2>&1 || true
    log "Chrome instalado e definido como navegador padrao"

    # --- primeira execucao direta no navegador: sem ToS, sem prompt de
    # --- navegador padrao, sem envio de estatisticas de uso
    install -d -m 0755 /etc/opt/chrome/policies/managed
    cat > /etc/opt/chrome/policies/managed/polouab.json <<'EOF'
{
  "MetricsReportingEnabled": false,
  "DefaultBrowserSettingEnabled": false,
  "PromotionalTabsEnabled": false,
  "BrowserSignin": 0,
  "UrlKeyedAnonymizedDataCollectionEnabled": false,
  "UserFeedbackAllowed": false
}
EOF
    chmod 0644 /etc/opt/chrome/policies/managed/polouab.json
    cat > /etc/opt/chrome/master_preferences <<'EOF'
{
  "distribution": {
    "skip_first_run_ui": true,
    "suppress_first_run_default_browser_prompt": true,
    "suppress_first_run_bisect": true,
    "make_chrome_default": false,
    "make_chrome_default_for_user": false,
    "import_bookmarks": false,
    "import_history": false,
    "import_search_engine": false,
    "welcome_page_on_os_upgrade_enabled": false,
    "do_not_create_desktop_shortcut": true
  },
  "browser": { "check_default_browser": false },
  "user_experience_metrics": { "reporting_enabled": false }
}
EOF
    chmod 0644 /etc/opt/chrome/master_preferences
    # atalhos abrem com --no-first-run --no-default-browser-check (idempotente)
    for f in /usr/share/applications/google-chrome.desktop /usr/share/applications/com.google.Chrome.desktop; do
        [ -f "$f" ] || continue
        grep -q -- '--no-first-run' "$f" && continue
        sed -i -E 's#^(Exec=/usr/bin/google-chrome(-stable)?)([[:space:]]|$)#\1 --no-first-run --no-default-browser-check\3#' "$f"
    done
    # perfil inicial do skel/guest: sem check de navegador padrao e sem metricas
    install -d -m 0755 "/etc/skel/.config/google-chrome/Default"
    cat > "/etc/skel/.config/google-chrome/Local State" <<'EOF'
{
  "browser": { "has_seen_welcome_page": true },
  "distribution": {
    "skip_first_run_ui": true,
    "suppress_first_run_default_browser_prompt": true,
    "make_chrome_default": false,
    "make_chrome_default_for_user": false,
    "welcome_page_on_os_upgrade_enabled": false
  },
  "user_experience_metrics": { "reporting_enabled": false }
}
EOF
    cat > "/etc/skel/.config/google-chrome/Default/Preferences" <<'EOF'
{
  "browser": { "check_default_browser": false },
  "profile": { "exit_type": "Normal", "exited_cleanly": true },
  "enable_metrics": false
}
EOF
    for h in "/home/$ADMIN_USER" "/home/$GUEST_USER"; do
        [ -d "$h" ] || continue
        install -d -m 0755 "$h/.config/google-chrome/Default"
        cp -f "/etc/skel/.config/google-chrome/Local State" "$h/.config/google-chrome/Local State" 2>/dev/null || true
        cp -f "/etc/skel/.config/google-chrome/Default/Preferences" "$h/.config/google-chrome/Default/Preferences" 2>/dev/null || true
        chown -R "$(basename "$h"):$(basename "$h")" "$h/.config/google-chrome" 2>/dev/null || true
    done
    log "Chrome: primeira execucao direta (sem ToS/prompt/estatisticas)"
else
    log "AVISO: google-chrome nao instalado (deb ausente?)"
fi

# ---------------------------------------------------------------- 6e2. caps de rede
# O repack das camadas squashfs nao preserva security.capability; reaplica nos
# binarios que a camada ORIGINAL tinha com cap (medido: unsquashfs -stat +
# getfattr -R na camada oficial). ATENCAO: o binario com cap e mtr-packet,
# nao o wrapper mtr; gst-ptp-helper tambem vinha com cap.
for spec in "/usr/bin/ping:cap_net_raw+ep" \
            "/usr/bin/mtr-packet:cap_net_raw+ep" \
            "/usr/lib/x86_64-linux-gnu/gstreamer1.0/gstreamer-1.0/gst-ptp-helper:cap_net_bind_service,cap_net_admin,cap_sys_nice+ep"; do
    bin="${spec%%:*}"; cap="${spec#*:}"
    if [ -x "$bin" ] && command -v setcap >/dev/null 2>&1; then
        setcap "$cap" "$bin" 2>/dev/null && log "cap $cap -> $bin" || log "AVISO: setcap falhou em $bin"
    fi
done

# (histórico) o Firefox snap saiu: a ISO do Polo não tem mais snapd nem seed de snaps.
cat > /usr/local/sbin/polouab-firstboot <<'PEOF'
#!/bin/bash
# Executa uma vez no primeiro boot: garante que nao sobrou nada do Firefox.
set -u
MARK=/var/lib/polouab-firstboot-done
[ -f "$MARK" ] && exit 0
DEBIAN_FRONTEND=noninteractive apt-get -y purge firefox >/dev/null 2>&1 || true
DEBIAN_FRONTEND=noninteractive apt-get -y autoremove --purge >/dev/null 2>&1 || true
rm -f /usr/share/applications/firefox.desktop /usr/local/share/applications/firefox.desktop 2>/dev/null || true
touch "$MARK"
exit 0
PEOF
chmod 0755 /usr/local/sbin/polouab-firstboot

cat > /etc/systemd/system/polouab-firstboot.service <<'EOF'
[Unit]
Description=Primeiro boot: remove o Firefox e conclui ajustes
After=network-online.target
[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/local/sbin/polouab-firstboot
[Install]
WantedBy=multi-user.target
EOF

# ---------------------------------------------------------------- 6c2. sem bluetooth
# bluez e' dependencia de libbluetooth3 (usada pelo NetworkManager): nao purgar libbluetooth3.
apt-get $APT_OPTS purge -y blueman bluez bluez-obexd bluez-cups >/dev/null 2>&1 || \
    log "AVISO: nao consegui purgar todo o stack bluetooth"
systemctl mask bluetooth.service bluetooth.target >/dev/null 2>&1 || true
cat > /etc/modprobe.d/polouab-bluetooth-blacklist.conf <<'EOF'
# Polo UAB: bluetooth desligado no hardware
blacklist btusb
blacklist bluetooth
blacklist btintel
blacklist btrtl
blacklist btqca
blacklist btbcm
blacklist btmtk
EOF
rm -f /etc/xdg/autostart/blueman.desktop /etc/xdg/xdg-Lubuntu/autostart/blueman.desktop \
      /usr/share/applications/blueman*.desktop /usr/share/Lubuntu/applications/blueman*.desktop
if command -v bluetoothctl >/dev/null 2>&1; then
    log "AVISO: bluetoothctl ainda presente"
else
    log "bluetooth removido (pacotes, servico e modulos)"
fi

# ---------------------------------------------------------------- 6c3. so o Firefox sai
DEBIAN_FRONTEND=noninteractive apt-get $APT_OPTS purge -y firefox >/dev/null 2>&1 || true
rm -f /usr/share/applications/firefox.desktop /usr/local/share/applications/firefox.desktop

# ---------------------------------------------------------------- 6f. desktop minimalista
# 1) so a sessao Lubuntu no SDDM
rm -f /usr/share/xsessions/lxqt.desktop /usr/share/xsessions/openbox.desktop
# 2) uma unica area de trabalho
if [ -f /etc/xdg/openbox/rc.xml ]; then
    sed -i '/<desktops>/,/<\/desktops>/ s|<number>[0-9]\+</number>|<number>1</number>|' /etc/xdg/openbox/rc.xml
fi

# 3) painel: menu, atalhos, janelas, bandeja e relogio (sem multiplas telas/montagem/volume)
mkdir -p /etc/xdg/lxqt /etc/skel/.config/lxqt
cat > /etc/xdg/lxqt/panel.conf <<'EOF'
panels=panel1

[panel1]
plugins=fancymenu,taskbar,statusnotifier,worldclock
position=Bottom
desktop=0

[fancymenu]
type=fancymenu
alignment=Left
filterClear=true
autoSel=true
autoSelDelay=150

[taskbar]
type=taskbar
buttonWidth=180
closeOnMiddleClick=true
groupingEnabled=true

[worldclock]
type=worldclock

[statusnotifier]
alignment=Right
type=statusnotifier
EOF
cp /etc/xdg/lxqt/panel.conf /etc/skel/.config/lxqt/panel.conf

# 4) atalhos de laboratorio (desktop + lançador rapido)
mkdir -p /etc/skel/Desktop
# Symlink para /usr/share/applications, NAO copia. Motivo medido no fonte do libfm-qt
# (fileinfo.cpp isExecutableType): entry de desktop que e "shortcut" apontando para algo
# dentro de /usr/share/ nao conta como executavel -> isTrustable()=true -> sem emblema de
# "lancador nao confiavel" e sem dialogo. Com copia em ~/Desktop o atributo que decide e
# metadata::trust, que precisa do gvfsd-metadata (nao existe nesta ISO): `gio set
# metadata::trusted true` falha com "Nao ha suporte a definicao do atributo" = no-op.
for app in google-chrome libreoffice-writer libreoffice-calc libreoffice-impress; do
    if [ -f "/usr/share/applications/$app.desktop" ]; then
        ln -sfn "/usr/share/applications/$app.desktop" "/etc/skel/Desktop/$app.desktop"
    fi
done
# pcmanfm-qt pede confirmacao para lancadores "nao confiaveis": marca como confiaveis
if command -v gio >/dev/null 2>&1; then
    for f in /etc/skel/Desktop/*.desktop; do
        gio set -t string "$f" metadata::trusted true >/dev/null 2>&1 || true
    done
fi

# lancador do desktop executa direto, sem o dialogo "Executar / Abrir"
# (pcmanfm-qt/libfm-qt: [Behavior] QuickExec=true). Roda no fim da secao 6, depois
# dos arquivos serem escritos/copiados (senao o heredoc/cp sobrescreve o ajuste).

# 5) area de trabalho sem Home/Lixeira/Computador/Rede
if [ -f /usr/share/pcmanfm-qt/lxqt/settings.conf ]; then
    sed -i 's/^DesktopShortcuts=.*/DesktopShortcuts=/' /usr/share/pcmanfm-qt/lxqt/settings.conf
fi
mkdir -p /etc/xdg/pcmanfm-qt/lxqt /etc/skel/.config/pcmanfm-qt/lxqt
cat > /etc/xdg/pcmanfm-qt/lxqt/settings.conf <<'EOF'
[Desktop]
DesktopShortcuts=
WallpaperMode=stretch
Wallpaper=/usr/share/lxqt/wallpapers/waves-logo.png
BgColor=#000000
FgColor=#ffffff
ShowHidden=false
[Behavior]
QuickExec=true
UseTrash=true
ConfirmDelete=true
[System]
IconThemeName=Papirus
Terminal=qterminal
Archiver=lxqt-archiver
EOF
cp /etc/xdg/pcmanfm-qt/lxqt/settings.conf /etc/skel/.config/pcmanfm-qt/lxqt/settings.conf

# 6) aplica nos homes ja existentes (polouab tem home persistente)
for u in "$ADMIN_USER" "$GUEST_USER"; do
    h="/home/$u"
    [ -d "$h" ] || continue
    rm -f "$h"/Desktop/computer.desktop "$h"/Desktop/network.desktop \
          "$h"/Desktop/trash-can.desktop "$h"/Desktop/user-home.desktop \
          "$h"/Desktop/lubuntu-manual.desktop 2>/dev/null
    mkdir -p "$h/Desktop" "$h/.config/lxqt"
    for app in google-chrome libreoffice-writer libreoffice-calc libreoffice-impress; do
        [ -f "/usr/share/applications/$app.desktop" ] || continue
        ln -sfn "/usr/share/applications/$app.desktop" "$h/Desktop/$app.desktop"
    done
    if command -v gio >/dev/null 2>&1; then
        for f in "$h"/Desktop/*.desktop; do
            gio set -t string "$f" metadata::trusted true >/dev/null 2>&1 || true
        done
    fi
    cp -f /etc/skel/.config/lxqt/panel.conf "$h/.config/lxqt/panel.conf" 2>/dev/null || true
    mkdir -p "$h/.config/pcmanfm-qt/lxqt"
    cp -f /etc/skel/.config/pcmanfm-qt/lxqt/settings.conf "$h/.config/pcmanfm-qt/lxqt/settings.conf" 2>/dev/null || true
    chown -R "$u:$u" "$h/Desktop" "$h/.config" "$h/.local" 2>/dev/null || true
done
log "desktop minimalista: so Lubuntu, 1 area de trabalho, atalhos Chrome+LibreOffice"

# 6c) lancador do desktop executa direto, sem o dialogo "Executar / Abrir"
# (pcmanfm-qt/libfm-qt: [Behavior] QuickExec=true). Aqui, depois de todo heredoc/cp.
for f in /etc/xdg/xdg-Lubuntu/pcmanfm-qt/lxqt/settings.conf \
         /etc/xdg/pcmanfm-qt/lxqt/settings.conf \
         /usr/share/pcmanfm-qt/lxqt/settings.conf \
         /etc/skel/.config/pcmanfm-qt/lxqt/settings.conf \
         "/home/$ADMIN_USER/.config/pcmanfm-qt/lxqt/settings.conf" \
         "/home/$GUEST_USER/.config/pcmanfm-qt/lxqt/settings.conf"; do
    [ -f "$f" ] || continue
    # pcmanfm-qt settings.cpp le a chave em PascalCase: [Behavior] QuickExec (settings.cpp usa QStringLiteral("QuickExec"); quickExec em minusculo e ignorado)
    if grep -q '^\[Behavior\]' "$f"; then
        if grep -q '^QuickExec=' "$f"; then
            sed -i 's/^QuickExec=.*/QuickExec=true/' "$f"
        else
            sed -i '/^\[Behavior\]/a QuickExec=true' "$f"
        fi
        grep -q '^QuickExec=' "$f" && sed -i 's/^QuickExec=.*/QuickExec=true/' "$f"
    else
        printf '\n[Behavior]\nQuickExec=true\n' >> "$f"
    fi
    chmod 0644 "$f" 2>/dev/null || true
    log "pcmanfm-qt: lancadores executam direto ($f)"
done

# ---------------------------------------------------------------- 6d. wifi POLOUAB
# Sem economia de energia e priorizando 5 GHz (com fallback 2.4 GHz).
mkdir -p /etc/NetworkManager/conf.d
cat > /etc/NetworkManager/conf.d/99-polouab-wifi.conf <<'EOF'
[connection]
wifi.powersave=2

[device]
wifi.scan-rand-mac-address=no
EOF

# o arquivo do Ubuntu liga powersave: sobrescreve
if [ -f /etc/NetworkManager/conf.d/default-wifi-powersave-on.conf ]; then
    sed -i 's/^wifi\.powersave[[:space:]]*=.*/wifi.powersave=2/' \
        /etc/NetworkManager/conf.d/default-wifi-powersave-on.conf
fi

mkprofile() { # mkprofile <arquivo> <secao-wifi-extra> <prioridade> <id>
    _uuid=""
    if [ -f "/etc/NetworkManager/system-connections/$1" ]; then
        _uuid="$(sed -n 's/^uuid=//p' "/etc/NetworkManager/system-connections/$1" | head -1)"
    fi
    if [ -z "${_uuid:-}" ]; then
        _uuid="$(uuidgen 2>/dev/null || cat /proc/sys/kernel/random/uuid 2>/dev/null || od -An -N16 -tx1 /dev/urandom | tr -d " \n" | sed "s/^\(.\{8\}\)\(.\{4\}\)\(.\{4\}\)\(.\{4\}\)\(.\{12\}\)$/\1-\2-\3-\4-\5/")"
    fi
    cat > "/etc/NetworkManager/system-connections/$1" <<EOF
[connection]
id=$4
uuid=$_uuid
type=wifi
autoconnect=true
autoconnect-priority=$3

[wifi]
mode=infrastructure
ssid=POLOUAB
$2
powersave=2
cloned-mac-address=permanent

[wifi-security]
key-mgmt=wpa-psk
psk=@uab2015#

[ipv4]
method=auto

[ipv6]
method=auto
addr-gen-mode=stable-privacy
EOF
    chmod 600 "/etc/NetworkManager/system-connections/$1"
    chown root:root "/etc/NetworkManager/system-connections/$1"
}
install -d /etc/NetworkManager/system-connections
mkprofile "POLOUAB.nmconnection"      "band=a"  110 "POLOUAB"
mkprofile "POLOUAB-24ghz.nmconnection" "band=bg" 100 "POLOUAB-24ghz"
log "wifi: perfis POLOUAB (5GHz/110) e POLOUAB-24ghz (2.4GHz/100) gravados"
# faz o NetworkManager reler os perfis agora (no chroot o NM nao roda: ignora erro)
nmcli connection reload >/dev/null 2>&1 || true

# drivers wifi sem economia de energia
cat > /etc/modprobe.d/polouab-wifi-powersave.conf <<'EOF'
# Polo UAB: sem economia de energia no wifi
options iwlwifi power_save=0
options iwlmvm power_scheme=1
options ath9k ps_enable=0
options rtw88_core disable_lps_deep=y
options rtl8192ee ips=0 fwlps=0 swlps=0
options rtl8821ae ips=0 fwlps=0 swlps=0
options rtl8188ee ips=0 fwlps=0 swlps=0
EOF

# dongles wifi USB nao entram em autosuspend
cat > /etc/udev/rules.d/50-polouab-usb-noautosuspend.rules <<'EOF'
ACTION=="add", SUBSYSTEM=="usb", TEST=="power/control", ATTR{power/control}="on"
EOF

cat > /usr/local/sbin/polouab-wifi-tune <<'PEOF'
#!/bin/bash
# Regdomain BR + power save off em todas as interfaces wifi.
set -u
/usr/sbin/iw reg set BR 2>/dev/null || true
for w in /sys/class/net/*/wireless; do
    [ -e "$w" ] || continue
    dev="$(basename "$(dirname "$w")")"
    /usr/sbin/iw dev "$dev" set power_save off 2>/dev/null || true
done
exit 0
PEOF
chmod 0755 /usr/local/sbin/polouab-wifi-tune

cat > /etc/systemd/system/polouab-wifi-tune.service <<'EOF'
[Unit]
Description=Ajusta wifi: regdomain BR e sem economia de energia
After=NetworkManager.service network.target
Wants=NetworkManager.service
[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/local/sbin/polouab-wifi-tune
[Install]
WantedBy=multi-user.target
EOF

# ---------------------------------------------------------------- 6c3. sem snapd
# Os .snap saíram no corte do Tier A, então snap-*.mount falha em todo boot
# ("special device ... does not exist"). Lubuntu do laboratório não usa snap.
if dpkg -l snapd 2>/dev/null | grep -q '^ii'; then
    log "removendo snapd (nao usado; Chrome e' deb)"
    DEBIAN_FRONTEND=noninteractive apt-get $APT_OPTS purge -y snapd >/dev/null 2>&1 || \
        log "AVISO: purge do snapd falhou"
fi
rm -rf /snap /var/snap /var/lib/snapd 2>/dev/null || true
rm -f /etc/systemd/system/snap-*.mount /etc/systemd/system/snapd.* \
      /etc/systemd/system/snap.* /etc/systemd/system/multi-user.target.wants/snapd.* 2>/dev/null || true
systemctl mask snapd.service snapd.socket snapd.seeded.service >/dev/null 2>&1 || true

# ---------------------------------------------------------------- 6k. watchdog TCO, energia e console
# O kernel 7.0.0-30 do Ubuntu 26.04 blacklista o driver iTCO_wdt
# (/usr/lib/modprobe.d/blacklist_linux_*.conf). Se a BIOS arma o watchdog TCO,
# ninguem pinga o hardware e a maquina desliga sozinha no tempo fixo do BIOS
# (LED apaga / cooler para). Carrega o driver e habilita o ping pelo systemd.
if [ -f /usr/lib/modprobe.d/blacklist_linux_7.0.0-30-generic.conf ] && \
   grep -q '^blacklist iTCO_wdt' /usr/lib/modprobe.d/blacklist_linux_7.0.0-30-generic.conf; then
    sed -i 's/^blacklist iTCO_wdt/#blacklist iTCO_wdt (polouab: watchdog TCO precisa do driver)/' \
        /usr/lib/modprobe.d/blacklist_linux_7.0.0-30-generic.conf || true
fi
install -d /etc/modules-load.d
echo iTCO_wdt > /etc/modules-load.d/iTCO_wdt.conf
install -d /etc/systemd/system.conf.d
cat > /etc/systemd/system.conf.d/10-polouab-watchdog.conf <<'EOF'
[Manager]
RuntimeWatchdogSec=60s
RebootWatchdogSec=10min
EOF
install -d /etc/systemd/logind.conf.d
cat > /etc/systemd/logind.conf.d/50-polouab-power.conf <<'EOF'
[Login]
HandlePowerKey=ignore
HandlePowerKeyLongPress=ignore
HandleSuspendKey=ignore
HandleHibernateKey=ignore
HandleLidSwitch=ignore
HandleLidSwitchExternalPower=ignore
HandleRebootKey=ignore
IdleAction=ignore
EOF
# LXQt: tecla XF86PowerOff/Sleep nao desliga (default e' shutdown imediato)
if [ -f /etc/xdg/xdg-Lubuntu/lxqt/lxqt-powermanagement.conf ]; then
    grep -q '^powerKeyAction=' /etc/xdg/xdg-Lubuntu/lxqt/lxqt-powermanagement.conf || \
        printf 'powerKeyAction=-1\nsuspendKeyAction=-1\nhibernateKeyAction=-1\nidlenessACAction=-1\nidlenessBatteryAction=-1\npowerLowAction=-1\n' \
        >> /etc/xdg/xdg-Lubuntu/lxqt/lxqt-powermanagement.conf
fi
# console: KEYMAP em /etc/vconsole.conf (o keyboard-configuration nao le /etc/default/keyboard)
echo 'KEYMAP=br-abnt2' > /etc/vconsole.conf

# precedencia XDG: a sessao le /etc/xdg/xdg-Lubuntu antes de /etc/xdg
install -d /etc/xdg/xdg-Lubuntu/lxqt
cp -f /etc/xdg/lxqt/panel.conf /etc/xdg/xdg-Lubuntu/lxqt/panel.conf 2>/dev/null || true
if [ -f /etc/xdg/xdg-Lubuntu/openbox/rc.xml ]; then
    sed -i '/<desktops>/,/<\/desktops>/ s|<number>[0-9]\+</number>|<number>1</number>|' /etc/xdg/xdg-Lubuntu/openbox/rc.xml
fi
if [ -f /etc/xdg/xdg-Lubuntu/lxqt/session.conf ]; then
    sed -i 's/^BROWSER=.*/BROWSER=google-chrome/' /etc/xdg/xdg-Lubuntu/lxqt/session.conf
fi
if [ -f /etc/xdg/xdg-Lubuntu/mimeapps.list ]; then
    sed -i -E 's/^(text\/html|x-scheme-handler\/(http|https|about|unknown)|application\/xhtml\+xml)=.*/\1=google-chrome.desktop/' \
        /etc/xdg/xdg-Lubuntu/mimeapps.list
fi
log "watchdog TCO habilitado + logind/LXQt sem poweroff por tecla + xdg-Lubuntu ajustado"

# ---------------------------------------------------------------- 7. hostname/servicos
echo "$HOSTNAME_DEFAULT" > /etc/hostname
grep -q "$HOSTNAME_DEFAULT" /etc/hosts || echo "127.0.1.1 $HOSTNAME_DEFAULT" >> /etc/hosts

for u in ssh.service guest-home-reset.service polouab-ssh-hostkeys.service \
         polouab-wifi-tune.service polouab-firstboot.service \
         polouab-shutdown.timer polouab-shutdown-warn.timer; do
    systemctl enable "$u" >/dev/null 2>&1 || log "AVISO: enable falhou: $u"
done
case "$DM" in
    sddm)    systemctl enable sddm.service    >/dev/null 2>&1 || true ;;
    lightdm) systemctl enable lightdm.service >/dev/null 2>&1 || true ;;
esac

# ---------------------------------------------------------------- 8. limite de log (journald)
# Disco dos laboratorios e' pequeno e o journal cresce sozinho: teto fixo de 200 MB,
# 30 dias de retencao. Idempotente.
log "limitando o journal (SystemMaxUse=200M)"
install -d -m 0755 /etc/systemd/journald.conf.d
cat > /etc/systemd/journald.conf.d/00-polouab-limits.conf <<'EOF'
[Journal]
SystemMaxUse=200M
SystemMaxFileSize=32M
RuntimeMaxUse=64M
MaxRetentionSec=30day
EOF
systemctl restart systemd-journald >/dev/null 2>&1 || true
journalctl --vacuum-size=200M >/dev/null 2>&1 || true

if [ -x /usr/sbin/sshd ]; then
    log "OK: sshd presente"
else
    log "ERRO: /usr/sbin/sshd ausente - openssh-server nao instalado"
fi
log "concluido: admin=$ADMIN_USER guest=$GUEST_USER dm=$DM shutdown=$SHUTDOWN_HHMM"
