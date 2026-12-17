# ISO Polo UAB — Lubuntu 26.04.1 customizada

Gerada em 14/10/2026; **regerada em 16/10/2026** com as capabilities da camada A restauradas
(`security.capability` byte-exato rev2 em ping/mtr-packet/gst-ptp-helper) e o provision corrigido.
Base: `lubuntu-26.04.1-desktop-amd64.iso` (oficial, sha256 conferido).

## Arquivo final

- `lubuntu-26.04.1-polouab-v9.iso` (~2,33 G) — **versão atual**. Igual ao v8 em comportamento
  (instalação automática, sem wizard) + nome padronizado **POLOUAB** em tudo (arquivos, units,
  hostname, labels, ISO) + **log completo da instalação gravado no disco alvo** + Chrome já
  configurado para abrir direto no navegador (sem ToS, sem prompt de navegador padrão, sem envio
  de estatísticas).
  21/10/2026: sha256 `9558de630a168b7aaf5f1b6b2234f8e1ab21c0811b5517052158a73d4a47beb8`
- Gravar: `sudo dd if=lubuntu-26.04.1-polouab-v9.iso of=/dev/sdX bs=8M status=progress oflag=sync`
- `lubuntu-26.04.1-poloab-v8.iso` — anterior, funciona (nome `poloab`, sem log no disco):
  sha256 `b55ba88b13fef1cce4f1ba05962eb2509c7ec0b9465079c664e965f40b7134e0`. Testado end-to-end
  no QEMU em BIOS e UEFI: instala, provisiona, **desliga sozinho** (`reboot: Power down`) e o disco
  instalado boota (GRUB + hostname `polouab-*` + login).
- **v7 NÃO usar**: parava em "Please remove the installation medium, then press ENTER" no fim da
  instalação e não desligava — o drop-in do `casper.service` só acrescentava `ExecStart=/bin/true`
  à lista em vez de substituir o `/sbin/casper-stop`. Corrigido no v8 com `ExecStart=` (vazio) antes.
- Versões antigas, **não usar**: `-v1-semsysarea` e `.bak` (System Area vazio → pendrive não
  reconhecido como bootável); `-v2-dbusquebrado` (instalador diz "não há partições para instalar");
  `-v5-semloglimit` (idêntica ao v6, sem teto de journal); `lubuntu-26.04.1-poloab.iso` (v6, wizard).

## Instalação automática (v7)

Liga a máquina pelo pendrive → tela de texto avisa que o disco interno vai ser apagado →
**ESC nos primeiros 15 s** cancela e cai no desktop (Calamares continua lá para o modo manual)
→ senão instala sozinho e **desliga** ao terminar.

O que o `polouab-autoinstall` (camada live, rodado por `polouab-autoinstall.service` em `tty1`
antes do `display-manager`) faz, sem KPMcore/Calamares:

1. disco alvo = maior disco interno não removível que não seja a mídia live
   (NVMe/mmcblk inclusive); `sgdisk --zap-all` + `wipefs` + `mdadm --zero-superblock`
   (mata tabela velha e resto de fakeraid)
2. GPT: 1 MiB `bios_grub` + 512 MiB ESP (vfat) + raiz ext4 (`-m 1`)
3. `rsync -aHAX` das camadas `minimal` → `minimal.standard` → `polouab` na raiz nova
4. chroot: `/etc/fstab` por UUID, locale `pt_BR.UTF-8` + fuso `America/Sao_Paulo`,
   teclado `br-abnt2` (X11 + console), `machine-id` novo, `dracut -f`,
   grub **i386-pc** sempre + **x86_64-efi** quando bootou em UEFI
   (debs `grub-efi-amd64*` offline em `/var/cache/polouab-efi`, `--removable` garante
   `/EFI/BOOT/BOOTX64.EFI` em firmware antigo sem NVRAM)
5. `polouab-provision.sh` no chroot (admin/guest/ssh/wifi/desligamento/Chrome...)
6. `poweroff` (o `casper.service` foi neutralizado com drop-in para não pedir ENTER)

Hostname único por máquina: serial do gabinete (`product_serial`) → MAC da primeira placa
(não `lo`) → hora. Formato `polouab-<6 hex>`. Assim dá SSH em cada máquina sem conflito de
`known_hosts`.

Console serial habilitado no grub do sistema instalado
(`console=tty0 console=ttyS0,115200n8`) para diagnóstico sem monitor/teclado.

## O que a ISO faz

O sistema instalado já sai configurado (v7 aplica tudo automaticamente; no v6 era o Calamares
pedindo os cliques):

- `polouab` (admin, uid 1000, sudo/adm/video/...) — senha `232012`
- `guest` (uid 1001) sem senha utilizável; **autologin no SDDM** (sessão Lubuntu)
- `/home/guest` em **tmpfs 2 G** (`guest-home-reset.service`) → zera a cada boot;
  o resto do sistema e o apt do admin persistem
- **sshd** ativo, `PermitRootLogin no`, `AllowUsers polouab`; chaves de host únicas
  por máquina (`polouab-ssh-hostkeys.service`)
- **desligamento 23:00** (`polouab-shutdown.timer`) + aviso `wall` às 22:55
- teclado **br-abnt2** (X11 + console), regra polkit para o guest desligar/reiniciar
- **apps de laboratório**: **Google Chrome** instalado offline (deb embutido, ~137 MB,
  todas as deps já na base) e definido como navegador padrão (`x-www-browser`, `mimeapps.list`
  global + `/etc/skel`); o **Firefox (snap)** é removido no primeiro boot
  (`polouab-firstboot.service`). Escritório (LibreOffice completo), qpdfview, calculadora,
  terminal, arquivador, VLC e Transmission já vêm da base.
  - para tirar VLC/Transmission também: `apt-get -y purge transmission-qt vlc` no alvo
    (ou no script, antes do primeiro boot)
  - escolha do navegador por benchmark: Speedometer 3.1 (mar/2026) Chrome 49.0 × Firefox 38.2;
    Phoronix (Firefox 149 × Chrome 147 no Linux) também dá Chrome à frente
- **wifi POLOUAB**: perfil 5 GHz (prioridade 110) + fallback 2.4 GHz (100),
  powersave desligado em 3 níveis (perfil NM, conf.d do NM, modprobe.d) e
  `polouab-wifi-tune.service` aplicando `iw reg set BR` + `power_save off` no boot;
  USB sem autosuspend (dongles wifi); senha do wifi: `@uab2015#`

### Ícones do desktop executam direto (v11)

pcmanfm-qt mostra o diálogo "Executar / Abrir" para launcher (`.desktop`) não confiável. A chave é
`[Behavior] QuickExec=true` — **PascalCase**, medida em `pcmanfm/settings.cpp`
(`settings.value(QStringLiteral("QuickExec"), false)`), lida em `launcher.cpp:36` →
`setQuickExec()`, que em `libfm-qt/basicfilelauncher.cpp:240` faz `quickExec_ || isTrustable()`
escolher `DIRECT_EXEC`. Gravar `quickExec` (minúsculo) é **ignorado** — foi o erro do v9/v10
(o diálogo continuava aparecendo no teste de duplo-clique). O provision grava a chave em
`/etc/xdg/pcmanfm-qt/lxqt/settings.conf`, `/etc/xdg/xdg-Lubuntu/pcmanfm-qt/lxqt/settings.conf`
(este tem precedência sobre `/etc/xdg`), `/usr/share/pcmanfm-qt/lxqt/settings.conf`, no skel e nos
homes existentes — e faz isso **depois** dos heredocs/`cp` da seção 6, senão o arquivo é
sobrescrito.

### Chrome direto no navegador (v9)

Sem primeira-execução: abre no navegador, sem tela de termos, sem prompt de navegador padrão e
sem envio de estatísticas (opt-out). Três camadas, porque cada uma cobre um caminho diferente:

- `/etc/opt/chrome/policies/managed/polouab.json` — `MetricsReportingEnabled: false`,
  `DefaultBrowserSettingEnabled: false`, `PromotionalTabsEnabled: false`, `BrowserSignin: 0`,
  `UrlKeyedAnonymizedDataCollectionEnabled: false`. O Chrome lê esse diretório no boot
  (confirmado no log verbose: `config_dir_policy_loader.cc ... /etc/opt/chrome/policies/managed`).
- `/etc/opt/chrome/master_preferences` — `distribution.skip_first_run_ui`,
  `suppress_first_run_default_browser_prompt`, imports desligados.
- Atalhos `.desktop` com `--no-first-run --no-default-browser-check` (idempotente; o atalho do
  Desktop é copiado depois, então já sai com as flags) + perfil inicial em `/etc/skel/.config/google-chrome`
  (`has_seen_welcome_page`, `check_default_browser: false`, métricas desligadas). O guest recebe
  esse skel a cada boot via `guest-home-reset`.

Conferir no sistema instalado:

    grep -h Exec /usr/share/applications/google-chrome.desktop
    cat /etc/opt/chrome/policies/managed/polouab.json
    chrome://policy   # MetricsReportingEnabled / DefaultBrowserSettingEnabled = false

Componentes internos (achados do remaster):

- camada própria `casper/polouab.squashfs` (~1,5 M) com o script e os .deb do
  openssh-server (instalação offline) — declarada em
  `etc/calamares/modules/unpackfs.conf` e aplicada pelo `unpackfs`
- script de provisionamento: `usr/local/sbin/polouab-provision.sh` na camada,
  executado no alvo por `shellprocess@polouab` (definido em `settings.conf`)
- página/módulo `users` do Calamares removidos (usuários vêm do provisionamento)

## Como regerar

Camada de provisionamento (rápida, ~1 min):

    cd /mnt/Data/iso-build
    cp polouab-provision.sh delta/usr/local/sbin/
    rm -f iso/casper/polouab.squashfs
    ~/.local/opt/squashfs/usr/bin/mksquashfs delta iso/casper/polouab.squashfs \
        -comp xz -b 131072 -noappend -all-root

Camadas base (a partir de `tier-a/A` = minimal, `tier-a/B` = standard; **~3 min cada** a medir
pelo mksquashfs em xz -b 131072 -processors 8, i5-10300H — não 30-60 min):

    ~/.local/opt/squashfs/usr/bin/unsquashfs -f -d tier-a/A iso/casper/minimal.squashfs
    ~/.local/opt/squashfs/usr/bin/unsquashfs -f -d tier-a/B iso/casper/minimal.standard.squashfs
    python3 tier-a-apply.py                     # aplica o corte do Tier A nas duas arvores
    bash tier-a-caps.sh                         # reaplica security.capability + modos (sem sudo)
    fakeroot ~/.local/opt/squashfs/usr/bin/mksquashfs tier-a/A iso/casper/minimal.squashfs.new \
        -comp xz -b 131072 -noappend -all-root
    fakeroot ~/.local/opt/squashfs/usr/bin/mksquashfs tier-a/B iso/casper/minimal.standard.squashfs.new \
        -comp xz -b 131072 -noappend -all-root

ISO final — **obrigatório** `-as mkisofs` (o `-indev/-outdev -map … -boot_image any keep` descarta o
System Area → ISO sem MBR/GPT → alguns PCs não reconhecem o pendrive como bootável):

    xorriso -as mkisofs -o lubuntu-26.04.1-poloab.iso \
        -V 'Lubuntu 26.04.1 LTS amd64' \
        --grub2-mbr grub2-mbr.bin --protective-msdos-label \
        -partition_cyl_align off -partition_offset 16 --mbr-force-bootable \
        -append_partition 2 28732ac11ff8d211ba4b00a0c93ec93b efi-polouab.img \
        -appended_part_as_gpt -iso_mbr_part_type a2a0d0ebe5b9334487c068b6b72699c7 \
        -c /boot.catalog \
        -b /boot/grub/i386-pc/eltorito.img -no-emul-boot -boot-load-size 4 \
        -boot-info-table --grub2-boot-info \
        -eltorito-alt-boot -e --interval:appended_partition_2:all:: -no-emul-boot \
        -r -J -joliet-long -l iso

Auxiliares (extraídos do ISO oficial, não regenerar à mão):

    dd if=lubuntu-26.04.1-desktop-amd64.iso bs=512 count=16 of=mbr16.bin
    python3 -c "d=bytearray(open('mbr16.bin','rb').read()); d[446:]=b'\0'*(len(d)-446); open('grub2-mbr.bin','wb').write(d)"
    dd if=lubuntu-26.04.1-desktop-amd64.iso bs=512 skip=7660040 count=10296 of=efi-poloab.img

Conferir antes de gravar:

    xorriso -indev lubuntu-26.04.1-poloab.iso -report_system_area plain   # MBR + GPT (Appended2)
    xorriso -indev lubuntu-26.04.1-poloab.iso -report_el_torito plain     # BIOS + UEFI
    python3 -c "d=open('lubuntu-26.04.1-poloab.iso','rb').read(512); print(hex(d[510]),hex(d[511]))"  # 0x55 0xaa

Teste real de pendrive (o `-cdrom` esconde o defeito): imagem `truncate -s 8G usb.img` + `dd` do ISO,
bootada como `-device usb-storage`, em BIOS e em UEFI (ver skill `ubuntu-iso-remaster`).

Se mudar arquivos do Calamares (a camada `live`), é preciso reconstruir
`iso/casper/minimal.standard.live.squashfs` a partir de `live-full/`:

    fakeroot ~/.local/opt/squashfs/usr/bin/mksquashfs live-full iso/casper/minimal.standard.live.squashfs \
        -comp xz -b 131072 -noappend -all-root -pseudo-override \
        -p "/usr/lib/dbus-1.0/dbus-daemon-launch-helper m 4754 0 995"

**O `-p` não é opcional.** `-all-root` achata todo mundo para `root:root`; o
`dbus-daemon-launch-helper` precisa ser **`root:messagebus` (gid 995) com 4754**. Sem isso o
`dbus-daemon` do sistema não consegue executá-lo (`Permission denied`), então **nenhum serviço root via
D-Bus sobe** — inclusive o `kpmcore_externalcommand`. Resultado: o KPMcore devolve **0 devices**, o
Calamares mostra *"There are no partitions to install on."* e o check `storage` reprova com 0 GiB, mesmo
com disco visível no `lsblk`. Foi exatamente o bug que quebrou a instalação nas máquinas do polo
(19/10/2026). O binário é copiado da camada base para a `live` e sobrescreve o da base no overlay:

    ~/.local/opt/squashfs/usr/bin/unsquashfs -cat iso/casper/minimal.squashfs \
        usr/lib/dbus-1.0/dbus-daemon-launch-helper > live-full/usr/lib/dbus-1.0/dbus-daemon-launch-helper

Conferir depois de construir: `unsquashfs -lls …live.squashfs | grep dbus-daemon-launch-helper` tem que
sair `-rwsr-xr-- root/messagebus` (ou gid 995), nunca `root/root`.

A camada `live` também carrega: `polouab-noswap.service` (roda `swapoff -a` no boot — Calamares não
particiona disco com swap ativa), `polouab-diag.service` (grava `/var/log/polouab-diag.txt` + cópia em
`~/Desktop/diagnostico.txt` com lsblk/parted/dmesg/log do Calamares) e `/usr/local/bin/polouab-zerar-disco`
(zera a tabela de partição de um disco escolhido, com confirmação).

## Histórico de testes (QEMU/KVM, 21/10/2026)

v9 (BIOS, ISO final): instalação concluída e desliga sozinha sem prompt (440 s no build do Chrome;
573 s no build final com o `quickExec`). Conferido no
disco instalado (debugfs): `/var/log/polouab-autoinstall.log` (6,2 K) e
`/var/log/polouab-live-journal.log` (129 K), `hostname = polouab-<hex>`, `sshd` presente,
`/etc/opt/chrome/policies/managed/polouab.json`, `master_preferences`, os três `Exec` do
`google-chrome.desktop` com `--no-first-run --no-default-browser-check` e `quickExec=true` nos cinco
`pcmanfm-qt/lxqt/settings.conf`; zero linhas `ERRO`/`FALHOU` no log da instalação. Não medido: clicar
a tela do Chrome/ícone num PC real (sem GUI aqui) — a garantia vem das camadas de configuração acima.

Harness (v9+ tem `console=ttyS0` no grub do ISO, então dá para capturar serial bootando pelo próprio
grub; nos testes abaixo ainda se usou kernel/initrd extraídos):

    xorriso -osirrox on -indev lubuntu-26.04.1-poloab-v8.iso \
        -extract /casper/vmlinuz vmlinuz -extract /casper/initrd initrd
    qemu-img create -f qcow2 t.qcow2 40G
    qemu-system-x86_64 -enable-kvm -m 4096 -smp 4 -kernel vmlinuz -initrd initrd \
        -append "boot=casper quiet console=ttyS0,115200n8" \
        -cdrom lubuntu-26.04.1-poloab-v8.iso \
        -drive file=t.qcow2,if=virtio,format=qcow2 \
        -display none -serial file:install.log -no-reboot    # UEFI: + OVMF (q35, pflash)

Resultado v8 (BIOS): instalação 371 s até "concluido", `reboot: Power down` sem nenhum prompt,
0 ocorrências de "Please remove". Disco instalado boota: GRUB → `polouab-123456` → `login:`.
Resultado v8 (UEFI/OVMF): idem, com `instalando grub UEFI`, power down automático em 681 s e disco
bootável por UEFI. v7 (mesmo harness): aparece "Please remove the installation medium, then press
ENTER" e o QEMU fica travado — o defeito que motivou o v8.

## Camadas e armadilhas do repack (descoberto no repack 8)

- A ISO é **layered**: `minimal.squashfs` (base) + `minimal.standard.squashfs` (desktop,
  por cima) + `minimal.standard.live.squashfs` (só sessão live, inclui `/etc/calamares`).
  O `dpkg/status` da camada *standard* é o **completo** (1967 pacotes) — as duas camadas
  trazem um `status` próprio, então ao mexer no dpkg é preciso editar as duas.
- A árvore `union/` é apenas árvore de trabalho (já foi mutada por execuções do provision):
  **não** confundir com o sistema instalado. Medir sempre nas camadas.
- `dpkg .list` lista **diretórios** e a primeira linha é **`/.`**: apagar caminho de `.list`
  com `rm -rf` destrói a árvore inteira. Apagar **só arquivos/symlinks** e podar diretórios
  vazios depois (é o que `tier-a-apply.py` faz).
- Repack de squashfs **não preserva NENHUM xattr** (medido no v1/polouab: `unsquashfs -stat`
  dá 0 xattr ids no rebuild contra 2 no `minimal.squashfs` e 509 no `minimal.standard.squashfs`
  oficiais). No layer B os 509 ids são quase todos `trusted.overlay.*` (resíduo de build em
  overlayfs, inofensivo) — o único cap real é `/usr/lib/snapd/snap-confine`, irrelevante porque
  o snapd saiu. O que dói é o **layer A**: 3 arquivos com `security.capability`
  (`/usr/bin/ping`, `/usr/bin/mtr-packet` — ambos `cap_net_raw+ep` — e
  `.../gstreamer-1.0/gst-ptp-helper` — `cap_net_bind_service,cap_net_admin,cap_sys_nice+ep`).
  `ping` é 0755 (não setuid): sem o cap, usuário comum não roda ping/mtr, nem na sessão live.
  - Medir: `unsquashfs -stat <layer>.squashfs | grep 'xattr ids'` e, para achar os paths,
    `getfattr -R -h -m - -d <arvore>` (ver `tier-a-caps.sh` e `references` da skill
    `ubuntu-iso-remaster` para ler/gravar xattr sem root).
  - Corrigir: `bash tier-a-caps.sh` **antes** do mksquashfs (reaplica os caps em userns, sem sudo);
    `mksquashfs -all-root` então preserva o xattr. O provisionamento (`6e2. caps de rede`) também
    reaplica no instalado, mas ele só roda no alvo — a sessão live depende do cap estar na camada.
- Modo igual entre oficial e rebuild: só 4 arquivos diferem (`etc/sudoers` e `etc/sudoers.d/README`
  440→640; `etc/machine-id` e `usr/lib/udev/hwdb.bin` 444→644); setuid idêntico (19=19).
  Permissão **não** é causa de nada — o que muda de verdade é o xattr.
- Pacotes com arquivos ausentes mas `status` presente existem na base oficial
  (ex.: `fonts-croscore`, `fonts-crosextra-*`, `fonts-texgyre`): aparecem no dpkg e não
  existem no ISO. Conferir arquivo, não o `status`.

## Notas de ambiente

- **Não extrair as camadas em `/tmp`**: aqui `/tmp` é tmpfs (RAM). Duas camadas (~3,5 G) + a árvore
  extraída estouram o swap e a máquina **trava**. Extrair sempre em `/mnt/Data/iso-build` (disco).
- `unsquashfs`/`mksquashfs` estão extraídos em `~/.local/opt/squashfs/usr/bin`
  (o pacote não estava instalado).
- Extrair camadas exige `fakeroot` (devices/hardlinks) — `sudo` não é preciso.
- Chroot sem sudo: `unshare --map-users=0:$UID:1 --map-users=1:100000:65535 \
  --map-groups=0:$GID:1 --map-groups=1:100000:65535 --mount --fork bash chroot-verify.sh`
  (sem esse mapeamento o apt falha com "setgroups: Operation not permitted").
- Dentro do chroot, `apt` precisa de `-o APT::Sandbox::User=root` e `TMPDIR=/tmp`
  (TMPDIR inválido quebra o postinst de pacotes).
- Teste: QEMU/KVM UEFI + `qmp.py` (QMP: mouse absoluto, teclado, screendump).
  A tela do live escurece por DPMS — mandar uma tecla antes do `screendump`.

## Senhas

- admin `polouab` / `232012`; wifi `POLOUAB` / `@uab2015#`
- a senha do wifi fica em texto puro no perfil do NetworkManager (600 root:root)
  dentro da ISO — quem tiver o pendrive consegue ler

### Limpeza e desktop minimalista (repack 6/7)
- **bluetooth removido**: `apt purge blueman bluez bluez-obexd bluez-cups` (no alvo, via Calamares
  com `/proc` montado), `systemctl mask bluetooth.service bluetooth.target`, blacklist dos modulos
  (`btusb`, `bluetooth`, `btintel`, `btrtl`, `btqca`, `btbcm`, `btmtk`) em
  `/etc/modprobe.d/polouab-bluetooth-blacklist.conf`, autostart do blueman removido tambem de
  `/etc/xdg/xdg-Lubuntu/autostart/`.
  - NAO purgar `libbluetooth3`/`libspa-0.2-bluetooth`: o NetworkManager depende de `libbluetooth3`
    (purgar arrasta network-manager e voce perde o wifi).
- **Firefox fora de vez**: `apt purge firefox` no provisionamento + `snap remove --purge firefox`
  no `polouab-firstboot` (testado no alvo: "firefox removed").
- **so a sessao Lubuntu**: removidos `/usr/share/xsessions/{lxqt,openbox}.desktop`
  (nunca desinstalar o pacote `openbox` — e o WM do LXQt).
- **1 area de trabalho**: `<number>1</number>` em `/etc/xdg/openbox/rc.xml`.
- **painel minimo** (`/etc/xdg/lxqt/panel.conf` + `/etc/skel/.config/lxqt/panel.conf`):
  `plugins=fancymenu,taskbar,statusnotifier,worldclock` — sem pager de multiplas telas
  (`desktopswitch`), sem `mount`, `showdesktop`, `volume` nem `quicklaunch`.
  - o `quicklaunch` foi removido de proposito: o path dos lancadores nao e' documentado de forma
    confiavel no LXQt 2.x, e os apps ja ficam na area de trabalho + no menu.
- **area de trabalho limpa**: `DesktopShortcuts=` (vazio) em
  `/etc/xdg/pcmanfm-qt/lxqt/settings.conf` e no skel — o pcmanfm-qt materializa esses atalhos
  (Home/Lixeira/Computador/Rede/Manual) no binario, entao a config precisa estar no home do usuario;
  atalhos criados: `google-chrome`, `libreoffice-{writer,calc,impress}` em `/etc/skel/Desktop`
  como **symlink** para `/usr/share/applications/<app>.desktop` (flags do Chrome e edições futuras
  no entry valem sem recópia).
- **SDDM `Relogin=true`**: sem isso, um logout deixa o guest preso na tela de login (ele nao tem
  senha). Com `true`, o autologin volta sozinho.
- **/proc no chroot**: o `prerm` do bluez chama `invoke-rc.d` e falha sem `/proc`; rodar o unshare
  com `--pid` e `mount -t proc proc union/proc` resolve o purge.
- **selo de "lancador nao confiavel"** (emblema de exclamação) nos .desktop da area de trabalho:
  o selo depende de `FileInfo::isTrustable()`, que só é true com `metadata::trust == "true"`
  (libfm-qt `fileinfo.cpp:439`). Esse atributo só existe via gvfs: `gio set ... metadata::trusted
  true` falha com "Não há suporte à definição do atributo" porque a ISO **não** tem
  `gvfsd-metadata` (medido: `unsquashfs -l` das duas camadas, zero `gvfsd*`).
  - symlink para `/usr/share/applications` **não** resolve o selo: `isShortcut_` só é true para
    `G_FILE_TYPE_SHORTCUT`; symlink é `SYMBOLIC_LINK` → `isExecutableType()` continua true
    (caso descartado depois de testado no v10).
  - `QuickExec=true` remove o **diálogo** (o que importa para o usuário), mas não o selo.
  - para eliminar o selo: instalar `gvfs-daemons` no alvo e marcar `metadata::trusted` numa sessão
    gráfica (autostart por usuário; não funciona no chroot) — ainda NÃO implementado.
  - alternativa 100% limpa sem gvfs: tirar os .desktop da area de trabalho e usar o menu.
