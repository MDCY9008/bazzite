#!/usr/bin/env bash
set -euo pipefail

iso=$(realpath "${1:?ISO path required}")
work=$(mktemp -d)
trap 'rm -r -- "$work"' EXIT
mkdir -p vm-logs
xorriso -osirrox on -indev "$iso" \
    -extract /images/pxeboot/vmlinuz "$work/vmlinuz" \
    -extract /images/pxeboot/initrd.img "$work/initrd.img"

cp /usr/share/OVMF/OVMF_VARS_4M.fd "$work/vars.fd"
qemu-img create -f qcow2 "$work/target.qcow2" 40G
if sudo test -c /dev/kvm; then
    machine=(-accel kvm -cpu host)
else
    machine=(-accel tcg,thread=multi -cpu max)
fi
qemu=(sudo qemu-system-x86_64 -machine q35 "${machine[@]}" -smp 4 -m 9216
    -display none -monitor none -nic none -no-reboot
    -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd
    -drive "if=pflash,format=raw,file=$work/vars.fd"
    -drive "if=none,id=target,format=qcow2,file=$work/target.qcow2"
    -device virtio-blk-pci,drive=target,serial=BAZZITE-CI-EMPTY)

timeout 35m "${qemu[@]}" -cdrom "$iso" \
    -kernel "$work/vmlinuz" -initrd "$work/initrd.img" \
    -append 'root=live:CDLABEL=Bazzite-Live rd.live.image enforcing=0 console=ttyS0,115200 systemd.unit=multi-user.target bazzite.preload-smoke=1' \
    -serial stdio 2>&1 | tee vm-logs/install.log
grep -q '^BAZZITE_OFFLINE_INSTALL_OK' vm-logs/install.log
grep -q 'Pre-seeding target OSTree repo' vm-logs/install.log

timeout 15m "${qemu[@]}" -serial stdio 2>&1 | tee vm-logs/first-boot.log
grep -q '^BAZZITE_OFFLINE_FIRST_BOOT_OK' vm-logs/first-boot.log
