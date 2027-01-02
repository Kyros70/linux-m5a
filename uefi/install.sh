#!/system/bin/sh
set -e
cd "$(dirname "$0")"
B=/dev/block/by-name/blackbox
E=/data/local/tmp/esp
R=/data/local/tmp/linux
mkdir -p $E $R
if ! mount -t vfat $B $E 2>/dev/null; then
	dd if=$B of=/sdcard/Download/blackbox.bak bs=1M
	newfs_msdos -S 4096 $B
	mount -t vfat $B $E
fi
cp -r esp/. $E/
sync
umount $E
mount -t ext4 /dev/block/by-name/linux $R
tar -xzf modules.tar.gz -C $R/usr
mkdir -p $R/usr/share/alsa/ucm2
cp -r ucm/. $R/usr/share/alsa/ucm2/
sync
umount $R
echo DONE
