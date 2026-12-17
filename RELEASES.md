# iso-build — RELEASES

Manifesto de versões dos builds do PoloUAB. Criado em 02/11/2026 pela `eunomia`
porque não existia nenhum registro de qual ISO é a boa — só logs do xorriso.

## Canônica

| versão | arquivo | data | tamanho | sha256 |
|---|---|---|---|---|
| **v11** | `lubuntu-26.04.1-polouab-v11.iso` | 2026-10-21 11:21 | 2,28 GiB | `dc83848b4826058223192742831739839beb6bf397c0eb90763ffb39b8b59b21` |

Confirmado pelo Rui em 02/11/2026 como **a mais nova / a que vale**.

## Baseline

| arquivo | data | tamanho | papel |
|---|---|---|---|
| `tier-a/lubuntu-26.04.1-poloab-v1.iso` | 2026-10-14 | 3,79 GiB | build tier-a (o maior, com árvore completa) |

## Histórico — builds descartados (mover para `attic/`, não apagar sem revisão)

| arquivo | data | tamanho | motivo do descarte |
|---|---|---|---|
| `lubuntu-26.04.1-poloab.bak.iso` | 2026-10-16 | 2,28 GiB | backup manual da v1 |
| `lubuntu-26.04.1-poloab-v1-semsysarea.iso` | 2026-10-16 | 2,28 GiB | iteração sem sysarea |
| `lubuntu-26.04.1-poloab-v2-dbusquebrado.iso` | 2026-10-19 | 2,28 GiB | dbus quebrado |
| `lubuntu-26.04.1-poloab-v5-semloglimit.iso` | 2026-10-19 | 2,28 GiB | teste de loglimit |
| `lubuntu-26.04.1-poloab.iso` | 2026-10-19 | 2,28 GiB | nome sem versão (ambíguo) |
| `lubuntu-26.04.1-poloab-v7.iso` | 2026-10-20 | 2,28 GiB | superada |
| `lubuntu-26.04.1-poloab-v8.iso` | 2026-10-21 | 2,28 GiB | superada |
| `lubuntu-26.04.1-polouab-v9.iso` | 2026-10-21 | 2,28 GiB | superada |
| `lubuntu-26.04.1-polouab-v10.iso` | 2026-10-21 | 2,28 GiB | superada |

Total do histórico: 24,29 GiB (10 arquivos, incluindo o tier-a v1).

## Fontes (re-obtíveis na Canonical)

| arquivo | tamanho | origem |
|---|---|---|
| `lubuntu-26.04.1-desktop-amd64.iso` | 3,93 GiB | releases.ubuntu.com |
| `base2404/lubuntu-24.04.5-desktop-amd64.iso` | 4,06 GiB | releases.ubuntu.com |

## Inconsistência conhecida

`build-v2.log` termina com `Writing to 'stdio:lubuntu-26.04.1-poloab-v2.iso'
completed successfully` — esse arquivo não existe mais; foi renomeado para
`...-v2-dbusquebrado.iso`. Quem for rebuildar: o script nomeia sem sufixo de
estado, então o versionamento só sobrevive se for renomeado à mão. Corrigir o
script é trabalho do `hefesto`.

## Árvores de trabalho (regeneráveis, não são releases)

`union/` 6,0G · `tree-orig-A/` 4,6G · `tree-new-A/` 4,0G · `tree-orig-B-real/` 2,6G
· `tree-orig-B/` 2,6G · `tree-new-B/` 917M · baselines `A-orig.squashfs` 1,9G e
`B-orig.squashfs` 1,6G · `check{1..4}.squashfs` ≈ 0,33G · `t2g.qcow2` 6,3G (VM de teste)

Nada disso é release. São artefatos intermediários — regeneráveis a partir da ISO
de origem com o script de build.
