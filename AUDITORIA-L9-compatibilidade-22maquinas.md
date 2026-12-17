# AUDITORIA L9 — Compatibilidade da ISO Lubuntu 26.04.1 v11 com as 22 máquinas

Data: 17/12/2026 · Escopo: leitura apenas (ISO v11, camadas `A/min`, `p`, `L/live`; inventário 22 máquinas).
Base medida: `lubuntu-26.04.1-polouab-v11.iso` → Ubuntu 26.04.1 LTS ("resolute"), kernel **7.0.0-30-generic**, LXQt **2.3**, Mesa **26.0.8**, glibc **2.43**.

## Resumo executivo

- **ISA da CPU: OK.** Todos os 22 CPUs (inclusive Celeron E1500/Allendale e Pentium G2020/Ivy) são **x86-64 baseline (v1)**. O amd64 do Ubuntu 26.04 é compilado para **baseline** (`readelf -n` em libc, Qt6, LXQt, Mesa, Xorg: "x86 ISA needed: x86-64-baseline" ou nenhuma nota; 0 pacotes com ISA v2/v3; não há `glibc-hwcaps/x86-64-v*`). **A ISO não exige x86-64-v2/v3.** Confirmação de campo: as 13-16 máquinas medidas **já rodam Ubuntu 26.04.1 LTS** (inclusive Nº19, 1,4 Gi, Celeron E1500).
- **RAM: AVISO** nas 5 máquinas de 1,4–1,9 Gi (RISCO de OOM/travamento com Chrome). LXQt 2.3 idle = **745 MiB** (medido em Ubuntu 26.04.1) + **sem swap** (autoinstall cria só bios_grub + ESP + raiz; fstab não tem swap; não há zram-generator). 1,4 Gi → ~650 MiB livres para Chrome/LibreOffice → **vai trocar/pressionar memória; sem swap, OOM killer**. 2,9 Gi e acima: OK.
- **VGA: OK com ressalva para os 8 G31/G33 (POS-MIG31AG) e 1 NVIDIA G72.** Kernel tem `i915.ko` com os PCI IDs do G33/G31 (0x29C2, 0x29B2), Ivy (0x0152/0x0162/0x016A) e CoffeeLake (0x3E92/0x3E91/0x3E98/0x3E9B); Mesa tem `i915_dri.so` (Gallium i915g, gen3) e `crocus`/`iris`; Xorg tem `intel_drv.so` (SNA compilado com "Alviso (gen3)") e `modesetting`. **Mas** em G31/G33 de 2007 o 3D cai em `swrast`/llvmpipe (Mesa atual não acelera gen3: apenas fallback) — funciona, porém lento; Wayland/Compositing não é usado (X11+openbox). NVIDIA G72 (Nº23): `nouveau.ko` tem "GeForce 7300 SE/7200 GS" e `nv46_pci_new` → OK (2D/3D básico em software assistido).
- **Wi‑Fi: OK.** Firmware `linux-firmware` completo em zstd (174 arquivos iwlwifi, ath9k_htc, ath10k/11k/12k, rtlwifi 42, rtw88, rtw89, rtl_nic). Módulos: iwlwifi (+mvm/mld), ath9k/ath10k, rtw88/rtw89, rtl8xxxu, rtlwifi, r8192u etc. Firmware zst: kernel com `CONFIG_FW_LOADER_COMPRESS_ZSTD=y`.
- **Provision: sem perfil por hardware** (um único `polouab-provision.sh`; não lê RAM/CPU/VGA). OK por enquanto, mas não existe ajuste para as máquinas fracas (ex.: desligar compositor, limitar Chrome, ativar zram).
- **Disco: OK.** Discos 120 GB–1 TB (`ST3160318AS` 160 GB, `ST500DM002` 500 GB, `WD5000AAKX` 500 GB, `P4-120` 120 GB, `ST1000DM010` 1 TB). GPT com bios_grub 1 MiB + ESP 512 MiB + raiz ext4; sistema ~4,8 GB; requisito 25 GB → folga.
- **Suspeita do "desliga"**: não é ISA (máquinas rodam 26.04). O que a ISO tem é **timer 23:00**; nas 1,4–1,9 Gi o desligamento espontâneo ("ao abrir o desktop" / "depois de minutos") casa com **OOM/pressão de memória sem swap** ao subir Chrome + desktop, e também com problemas de firmware/ACPI em placas de 2007 (MIG31AG). Ver Ações.

## Tabela requisito → status → evidência

| Requisito | Status | Evidência (por modelo/arquivo) |
|---|---|---|
| CPU x86-64 baseline (todos os 22) | **OK** | `libc.so.6` → "x86 ISA needed: x86-64-baseline"; Qt6/LXQt/Mesa/sddm sem nota ISA ou IBT/SHSTK; 0 arquivos com ISA v2/v3 em 1895 `.so` e em `/usr/bin`; sem `glibc-hwcaps`. Inventário: 13 máquinas já em Ubuntu 26.04.1 (incl. Nº19 1,4 Gi/E1500, Nº13 E5200, Nº1-8 G2020) |
| CPU suporta v3 (AVX2) | **FALHA (mas irrelevante)** | G2020 (Ivy) e E1500/E5200 (Core2) **não** têm AVX2. Ubuntu 26.04 amd64 **é baseline**, então boota; só perde perf. Se algum pacote/apt passasse a `amd64v3` (apt não configurado: sem `99enable-amd64v3`), aí sim quebraria. Nenhum `x86-64-v2-support` instalado |
| Kernel sobe em BIOS legacy (placa 2007) | **OK** | kernel 7.0.0-30 amd64; `CONFIG_ATA_PIIX=y`, ahci, libata; ISO tem grub i386-pc; autoinstall grava grub `--target=i386-pc` + bios_grub sempre |
| RAM ≥ 2 Gi (realidade LXQt) | **OK para 17; AVISO p/ 5** | LXQt idle 745 MiB (Ubuntu 26.04.1, medido). Inventário: 1,4 Gi ×2 (Nº14, 19), 1,9 Gi ×1 (Nº11), 2,9 Gi ×3 (13,18,23), 3,3 Gi ×8, 3,8 Gi ×1 (17), 5,2 Gi ×1 (3), 7,6 Gi ×6. Nº14/19/11 sem swap → risco OOM |
| Swap / zram (máquinas 1,4 Gi) | **FALHA** | fstab gerado só com `/` e `/boot/efi`; `polouab-autoinstall` não cria swap; não há `zram-generator` na ISO (kernel tem `zram.ko` e `CONFIG_ZSWAP=y`, mas nada configurado) |
| Provision por perfil de hardware | **AVISO** | `polouab-provision.sh` (715 linhas) é único; não há grep por RAM/CPU/VGA; mesmo setup (LXQt + Chrome + LibreOffice) para 1,4 Gi e 7,6 Gi |
| GPU Intel G33/G31 (7 máquinas POS-MIG31AG + Nº23 com NVIDIA) | **AVISO (funciona, sem 3D HW)** | `i915.ko` com aliases 29C2/29B2; `i915_dri.so` = `libdril_dri.so` com `__driDriverGetExtensions_i915` (Gallium i915g, gen3); MESA: gen3 só em software (llvmpipe) — ver fórum Mint 2026. Xorg `intel_drv.so` SNA "Alviso (gen3)" e `modesetting_drv.so` presentes |
| GPU Intel Ivy/Haswell-class (8× POS-EIB75CO: 7×G2020 + 1×i3-3220) | **OK** | i915 aliases 0152/0162/016A (gen7); Mesa `iris_dri.so`, `crocus_dri.so`, `libvulkan_intel.so` (ANV gen7+) → aceleração HW |
| GPU CoffeeLake UHD630 (6× IPMH310G PRO, i5-9400) | **OK** | i915 aliases 3E92/3E91/3E98/3E9B; Mesa iris; Vulkan ANV |
| GPU NVIDIA G72 / GeForce 7200 GS / 7300 SE (Nº23) | **OK (básico)** | `nouveau.ko`: strings "GeForce 7300 SE/7200 GS", `nv46_pci_new`, device 0x01D3/0x01D0 etc.; Mesa `nouveau_dri.so` (NV40 family gallium); sem Vulkan NVK p/ NV46 (só Tesla+), mas X11/openbox usa GLX |
| Firmware Wi‑Fi iwlwifi/ath/rtl | **OK** | 543 entradas em `/usr/lib/firmware` (440 `.zst`); iwlwifi 174 (100/1000/2000/3160/3168/3945/4965/5000/5150/6000/6050/7260/7265/7265D/8000C/8265/9000/9260/AX...); ath9k_htc, ath10k QCA*, ath11k, ath12k; rtlwifi 42 (8188/8192/8723/8821), rtw88 12, rtw89; rtl_nic |
| Módulos Wi‑Fi | **OK** | kernel 7.0.0-30: iwlwifi (dvm/mld/mvm), ath/ath9k/ath10k/ath11k/ath12k/ath5k, rtw88_*, rtw89_*, rtl8xxxu, rtlwifi (rtl8188ee…rtl8821ae), rtl818x |
| Rede cabeada (enp2s0/enp5s0/ens33) | **OK** | r8169 (Realtek), e1000/e1000e, igb, igc (Intel); módulos presentes em `kernel/drivers/net/ethernet` |
| Disco 120 GB+ | **OK** | modelos medidos: ST3160318AS (160G), ST500DM002 (500G), WD5000AAKX (500G), P4-120 (120G), ST1000DM010 (1T); ISO ocupa ~4,8 GB |
| Partição/autoinstall GPT | **OK** | `sgdisk -n1 bios_grub(ef02) +512M ESP(ef00) + raiz(8300)`; grub i386-pc + x86_64-efi `--removable` |
| 32-bit | N/A | só amd64 na camada (`/usr/lib/x86_64-linux-gnu`) |
| Sessão gráfica em G31 | **AVISO** | X11+openbox+picom `backend="xrender"` (sem GL). picom está na camada standard (`/usr/bin/picom`), não na minimal — não falta no instalado |
| "Desliga ao abrir desktop / minutos" | **SUSPEITA não-ISA** | timer `polouab-shutdown.timer` 23:00; LXQt power mgmt sem timer (idle/blank não). Em 1,4–1,9 Gi: OOM ao abrir Chrome (sem swap). Em MIG31AG: ACPI de 2007 + i915 gen3 (problemas conhecidos de reboot/poweroff em G31/G33) |

## Análise por família

### 1. POS-MIG31AG — 7 máquinas (Nº11,13,14,17,18,19,23) — "ruim"
- CPU: Celeron E1500 (Allendale 65 nm: SSE2/SSSE3/SSE4.1 **não**, sem AVX), Pentium E5200 (Wolfdale: SSE4.1 sim, sem AVX2). **Passam baseline** (é o que a ISO pede); falham v2/v3, mas a ISO não usa v2/v3.
- RAM: 1,4 (14,19), 1,9 (11), 2,9 (13,18,23), 3,8 (17). **As 3 de 1,4–1,9 Gi são o ponto fraco.** LXQt idle 745 MiB → sobra ~650–1150 MiB; Chrome (155.0.8059.79) abre várias centenas de MiB; sem swap → OOM. **Ação:** zram ou swapfile de 1 Gi; ou trocar para openbox puro/Chrome com `--renderer-process-limit=1 --process-per-site`, e bloquear LibreOffice nessas 3.
- VGA G31/G33 (82G33/G31): i915 gen3 no kernel OK (display/KMS), 3D em software. Boot/desligamento: famílias G31/G33 têm histórico de ACPI (reboot/poweroff) em kernel novo — se o "desliga" só ocorre nesse modelo, testar `acpi=noirq`/`acpi=force` e `i915.enable_rc6=0` (não é ISA).
- Nº23 tem NVIDIA G72 (GeForce 7200 GS) + G31: nouveau OK 2D; o Xorg vai preferir nouveau na placa off-board. GL em software (NV40 gallium) — ok para desktop.
- Disco: 120–160 GB, ok.

### 2. POS-EIB75CO — 9 máquinas (Nº1-8, 22) — "mediana"
- CPU G2020 ×8 (Ivy Bridge, 2C, sem AVX2) + i3-3220 ×1. Passam baseline; v3 não, mas não é exigido. 3,3 Gi (×8) e 5,2 Gi (Nº3). LXQt+Chrome em 3,3 Gi: folga (~2,5 Gi) — **OK**.
- VGA Xeon E3-1200 v2/3rd Gen (HD 2500/4000, gen7): i915 0152/0162/016A + iris + ANV → **aceleração HW completa, OK**.
- Disco 160/500 GB.

### 3. IPMH310G PRO — 6 máquinas (Nº9,10,12,15,16,21) — "boa"
- i5-9400 (CoffeeLake), 7,6 Gi, UHD 630 (i915 3E92 + iris) → **OK total**; único ponto: 6 máquinas com mesmo hostname `polouab-string` no inventário (fora do escopo L9, mas afeta SSH/known_hosts).

## Ações concretas (curtas)

1. **Swap nas 5 máquinas de <2 Gi** (prioridade): habilitar zram (módulo `zram.ko` já existe; `systemd-zram-generator` não está na ISO) ou criar `/swapfile` 1 Gi no provision via drop-in/systemd unit condicional a `MemTotal<2Gi`. Evidência: fstab só tem `/` e `/boot/efi`; sem swap.
2. **Perfil por RAM no provision**: se `MemTotal < 2 Gi` → sem picom (já é xrender), Chrome com `--renderer-process-limit=1 --disable-gpu`, não autostart qlipper/nm-tray/xscreensaver; considerar `openbox` puro (já instalado) em vez de LXQt nessas 3. O `lxqt-powermanagement` + `xscreensaver-autostart` também podem ser removidos (economia).
3. **G31/G33 e o desligamento**: isolar se o desligamento ocorre só nos POS-MIG31AG. Testar `i915.enable_rc6=0 intel_idle.max_cstate=1` e depois `acpi=force`; conferir `journalctl -b -1`/`/var/log/polouab-*` no alvo. Não é ISA (CPU baseline).
4. **Não introduzir `amd64v3`**: não adicionar `APT::Architecture-Variants "amd64v3"` no provision (isso sim quebraria G2020/E5200/E1500, inclusive os que hoje rodam).
5. **NVIDIA Nº23**: aceitar nouveau 2D; se precisar GL, forçar `nouveau` e `swrast` fallback; não instalar driver proprietário (não suporta G72 em kernel 7.0).
6. **Wi-Fi**: OK; só confirmar no campo que os dongles D-Link/TP-Link (RTL8xxx) usam rtw88/rtl8xxxu (presentes) e não variante proprietária.
7. **Housekeeping**: `lxqt.picom.conf` usa xrender (ok); `picom` vem da camada standard (ok); `srv`/console serial já habilitados.

## Cadeia de evidência (caminhos)
- Inventário: `/home/rui/Projetos/PoloUAB/inventario-22maquinas.json` (22 registros: 9 EIB75CO, 7 MIG31AG, 6 IPMH310G), `INVENTARIO-2026-12-11.md` (13-16 medidas, todas "Ubuntu 26.04.1 LTS").
- Kernel: `A/min/lib/modules/7.0.0-30-generic/kernel/drivers/gpu/drm/{i915/i915.ko.zst,nouveau/nouveau.ko.zst}`, `boot/config-7.0.0-30-generic` (CONFIG_ATA_PIIX=y, CONFIG_FW_LOADER_COMPRESS_ZSTD=y, CONFIG_ZSWAP=y, CONFIG_ZRAM).
- Mesa/DRI: `A/min/usr/lib/x86_64-linux-gnu/dri/{i915,crocus,iris,nouveau,swrast,kms_swrast}_dri.so` (todos → `libdril_dri.so`).
- Xorg: `A/min/usr/lib/xorg/modules/drivers/{intel,modesetting,vesa,fbdev,nouveau}_drv.so`.
- Firmware: `A/min/usr/lib/firmware` (543 entradas; iwlwifi 174; rtlwifi 42; ath*; zstd).
- ISA: `readelf -n A/min/usr/lib/x86_64-linux-gnu/libc.so.6` → "x86 ISA needed: x86-64-baseline"; sem `glibc-hwcaps`; sem pacote `x86-64-v2-support`.
- Provision: `p/polouab/usr/local/sbin/polouab-provision.sh` (sem lógica por hardware).
- Autoinstall: `L/live/usr/local/sbin/polouab-autoinstall` (fstab sem swap; GPT bios_grub+ESP+root).
