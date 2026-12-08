#!/usr/bin/env bash
set -euo pipefail

exec >/dev/ttyS0 2>&1
[[ $(tr -d '[:space:]' </sys/block/vda/serial) == BAZZITE-CI-EMPTY ]]
test -z "$(ls -A /sys/class/net | grep -vx lo)"

source_ref=$(</usr/share/bazzite-preload/image-ref)
echo "BAZZITE_OFFLINE_INSTALL_START $source_ref"
cat >/run/bazzite-smoke.ks <<EOF
text
lang en_US.UTF-8
keyboard us
timezone UTC --utc
rootpw --lock
user --name=ci --lock
zerombr
ignoredisk --only-use=vda
clearpart --all --initlabel --drives=vda
autopart --type=plain --fstype=ext4 --noswap
bootloader --append="console=ttyS0,115200 systemd.unit=multi-user.target"
bootc --source-imgref=$source_ref --target-imgref=ghcr.io/ublue-os/bazzite-deck:stable
poweroff

%post --erroronfail
cat >/etc/systemd/system/bazzite-preload-first-boot.service <<'UNIT'
[Unit]
Description=Verify Bazzite CI first boot
[Service]
Type=oneshot
StandardOutput=tty
TTYPath=/dev/ttyS0
ExecStart=/usr/bin/bootc status
ExecStart=/usr/bin/echo BAZZITE_OFFLINE_FIRST_BOOT_OK
ExecStart=/usr/bin/systemctl --no-block poweroff
[Install]
WantedBy=multi-user.target
UNIT
systemctl enable bazzite-preload-first-boot.service
%end

%post --nochroot --erroronfail
echo BAZZITE_OFFLINE_INSTALL_OK >/dev/ttyS0
%end
EOF

exec anaconda --kickstart=/run/bazzite-smoke.ks --text
