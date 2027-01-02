#!/bin/sh
set -e
BASE=355b158d4462ab9c4a1b5b2f4718536185cfdd64
top=$PWD
if [ ! -d linux ]; then
	git init -q linux
	git -C linux fetch -q --depth 1 https://github.com/Seuj09/ums9230-mainline-linux $BASE
	git -C linux checkout -q FETCH_HEAD
fi
cd linux
git checkout -q .
git clean -qfd
for p in $top/patches/seuj09/*.patch $top/patches/*.patch; do git apply "$p"; done
sed '/^\tchosen {/,/^\t};/{/framebuffer {/,/};/d}' $top/ums9230-freeyond-m5a.dts > arch/arm64/boot/dts/sprd/ums9230-freeyond-m5a.dts
echo 'dtb-$(CONFIG_ARCH_SPRD) += ums9230-freeyond-m5a.dtb' >> arch/arm64/boot/dts/sprd/Makefile
cp $top/m5a_wdt.c arch/arm64/kernel/
echo 'obj-y += m5a_wdt.o' >> arch/arm64/kernel/Makefile
cp $top/panel-m5a-icnl9916.c drivers/gpu/drm/panel/
echo 'obj-y += panel-m5a-icnl9916.o' >> drivers/gpu/drm/panel/Makefile
cp -r $top/chipone_icnl9916 drivers/input/touchscreen/
echo 'obj-$(CONFIG_TOUCHSCREEN_CHIPONE_ICNL9916) += chipone_icnl9916/' >> drivers/input/touchscreen/Makefile
sed -i 's|^endif$|source "drivers/input/touchscreen/chipone_icnl9916/Kconfig"\nendif|' drivers/input/touchscreen/Kconfig
mkdir -p m5a
cp -r $top/firmware m5a/
export ARCH=arm64
[ "$(uname -m)" = aarch64 ] || export CROSS_COMPILE=aarch64-linux-gnu-
cp $top/config/arch-x6525.config .config
grep -v -E 'CMDLINE|INITRAMFS|BLK_DEV_INITRD' $top/m5a.config >> .config
printf 'CONFIG_CMDLINE=""\nCONFIG_EFI=y\nCONFIG_FB=y\nCONFIG_FB_EFI=y\nCONFIG_FRAMEBUFFER_CONSOLE=y\nCONFIG_EFI_STUB=y\n' >> .config
make -s olddefconfig
for c in EFI_STUB SCSI_UFS_SPRD EXT4_FS TOUCHSCREEN_CHIPONE_ICNL9916; do
	grep -q "^CONFIG_$c=y" .config || { echo "missing $c"; exit 1; }
done
make -s -j$(nproc) Image modules sprd/ums9230-freeyond-m5a.dtb
rm -rf $top/stage $top/out
mkdir -p $top/stage/esp/boot $top/stage/esp/loader/entries $top/stage/esp/EFI/BOOT $top/out
make -s modules_install INSTALL_MOD_PATH=$top/stage/mod INSTALL_MOD_STRIP=1
rm -f $top/stage/mod/lib/modules/*/build $top/stage/mod/lib/modules/*/source
tar -C $top/stage/mod -czf $top/stage/modules.tar.gz lib
rm -rf $top/stage/mod
cp arch/arm64/boot/Image arch/arm64/boot/dts/sprd/ums9230-freeyond-m5a.dtb $top/stage/esp/boot/
cp $top/uefi/loader.conf $top/stage/esp/loader/
cp $top/uefi/entries/m5a.conf $top/stage/esp/loader/entries/
D=http://deb.debian.org/debian
deb=$(curl -fsSL $D/dists/trixie/main/binary-arm64/Packages.xz | xz -dc | awk '/^Package: /{p=$2} /^Filename: /{if (p=="systemd-boot-efi") print $2}')
curl -fsSL -o $top/sdboot.deb $D/$deb
dpkg-deb --fsys-tarfile $top/sdboot.deb | tar -xO ./usr/lib/systemd/boot/efi/systemd-bootaa64.efi > $top/stage/esp/EFI/BOOT/BOOTAA64.EFI
test -s $top/stage/esp/EFI/BOOT/BOOTAA64.EFI
cp $top/uefi/install.sh $top/stage/
cp -r $top/ucm $top/stage/
tar -C $top/stage -czf $top/out/m5a-uefi-linux.tar.gz .
ls -l $top/out
