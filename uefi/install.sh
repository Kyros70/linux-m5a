#!/system/bin/sh
set -e
cd "$(dirname "$0")"
E=/data/local/tmp/esp
R=/data/local/tmp/linux
mkdir -p $E $R
mount -t vfat /dev/block/by-name/winesp $E
if [ -f $E/EFI/BOOT/BOOTAA64.EFI ] && [ ! -f $E/EFI/BOOT/BOOTAA64.win.bak ]; then
	cp $E/EFI/BOOT/BOOTAA64.EFI $E/EFI/BOOT/BOOTAA64.win.bak
fi
cp -r esp/. $E/
sync
umount $E
mount -t ext4 /dev/block/by-name/linux $R
tar -xzf modules.tar.gz -C $R/usr
sync
umount $R
echo DONE
