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
cp $top/ums9230-freeyond-m5a.dts arch/arm64/boot/dts/sprd/
echo 'dtb-$(CONFIG_ARCH_SPRD) += ums9230-freeyond-m5a.dtb' >> arch/arm64/boot/dts/sprd/Makefile
cp $top/m5a_handoff.c arch/arm64/kernel/
echo 'obj-y += m5a_handoff.o' >> arch/arm64/kernel/Makefile
cp $top/m5a_wdt.c arch/arm64/kernel/
cp $top/panel-m5a-icnl9916.c drivers/gpu/drm/panel/
echo 'obj-y += panel-m5a-icnl9916.o' >> drivers/gpu/drm/panel/Makefile
echo 'obj-y += m5a_wdt.o' >> arch/arm64/kernel/Makefile
cp -r $top/chipone_icnl9916 drivers/input/touchscreen/
echo 'obj-$(CONFIG_TOUCHSCREEN_CHIPONE_ICNL9916) += chipone_icnl9916/' >> drivers/input/touchscreen/Makefile
sed -i 's|^endif$|source "drivers/input/touchscreen/chipone_icnl9916/Kconfig"\nendif|' drivers/input/touchscreen/Kconfig
sed -i '/^static void __init setup_machine_fdt(phys_addr_t dt_phys)/i void __init m5a_handoff(void *lk, int capacity);\n' arch/arm64/kernel/setup.c
sed -i 's/^\(\s*\)if (!early_init_dt_scan(dt_virt, dt_phys)) {/\1if (dt_virt)\n\1\tm5a_handoff(dt_virt, size);\n\n&/' arch/arm64/kernel/setup.c
grep -q 'm5a_handoff(dt_virt, size)' arch/arm64/kernel/setup.c
cp $top/initramfs.list .
mkdir -p m5a
cp $top/init m5a/
rm -rf m5a/firmware
cp -r $top/firmware m5a/
if [ "$(uname -m)" = aarch64 ]; then
	cp /bin/busybox m5a/busybox
else
	export CROSS_COMPILE=aarch64-linux-gnu-
	. /etc/os-release
	ports=http://ports.ubuntu.com/ubuntu-ports
	deb=$(curl -fsSL $ports/dists/$VERSION_CODENAME/main/binary-arm64/Packages.xz | xz -dc |
		awk '$1=="Package:"{p=$2} p=="busybox-static" && $1=="Filename:"{print $2}')
	curl -fsSL -o busybox.deb $ports/$deb
	dpkg-deb -x busybox.deb busybox-arm64
	cp "$(find busybox-arm64 -type f -name busybox)" m5a/busybox
fi
(cd $top && find ucm -type d | sed 's|.*|dir /& 755 0 0|'; find ucm -type f | sed 's|.*|file /& m5a/& 644 0 0|') >>initramfs.list
cp -r $top/ucm m5a/
export ARCH=arm64
make -s defconfig
sed -i '/^CONFIG_ARCH_[A-Z0-9_]*=y/{/ARCH_SPRD/!{/^CONFIG_ARCH_\(ACTIONS\|AIROHA\|SUNXI\|ALPINE\|APPLE\|ARTPEC\|AXIADO\|BCM\|BERLIN\|BLAIZE\|BST\|CIX\|EXYNOS\|SPARX5\|K3\|LG1K\|HISI\|KEEMBAY\|MEDIATEK\|MESON\|MICROCHIP\|MMP\|MVEBU\|NXP\|LAYERSCAPE\|MXC\|S32\|MA35\|NPCM\|PENSANDO\|QCOM\|REALTEK\|RENESAS\|ROCKCHIP\|SEATTLE\|INTEL_SOCFPGA\|SOPHGO\|STM32\|SYNQUACER\|TEGRA\|TESLA_FSD\|TI\|THUNDER\|THUNDER2\|UNIPHIER\|VEXPRESS\|VISCONTI\|XGENE\|ZYNQMP\)[A-Z0-9_]*=y/s/^\(.*\)=y/# \1 is not set/}}' .config
cat $top/m5a.config >> .config
make -s olddefconfig
for c in SPRD_AGDSP SND_SOC_SPRD_UMS9230 SPRD_WCN_REMOTEPROC RPMSG_SPRD_SIPC SPRD_MBOX CFG80211 SC23XX_SIPC BT_SPRDSIPC RFKILL ARCH_SPRD SPRD_UMS9230_CLK SCSI_UFS_SPRD USB_MUSB_SPRD USB_CONFIGFS_ACM DRM_SIMPLEDRM FRAMEBUFFER_CONSOLE REGULATOR_SC2730 DRM_SPRD DRM_PANFROST SPRD_IOMMU BACKLIGHT_PWM INITRAMFS_FORCE CMDLINE_FORCE; do
	grep -q "^CONFIG_$c=y" .config || { echo "missing $c"; exit 1; }
done
make -s sprd/ums9230-freeyond-m5a.dtb
(echo 'static const u8 m5a_dtb[] __initconst __aligned(8) = {'
 xxd -i < arch/arm64/boot/dts/sprd/ums9230-freeyond-m5a.dtb
 echo '};') > arch/arm64/kernel/m5a_dtb.h
make -s -j$(nproc) Image
mkdir -p $top/out
mkdir -p m5a/py/gki
echo 'generate_gki_certificate = None' > m5a/py/gki/generate_gki_certificate.py
mkdir -p m5a/rd/first_stage_ramdisk
(cd m5a/rd && find . | cpio -o -H newc -R 0:0 | gzip -9n) > m5a/ramdisk.gz
PYTHONPATH=m5a/py mkbootimg --header_version 4 --ramdisk m5a/ramdisk.gz --kernel arch/arm64/boot/Image -o $top/out/boot-mainline-m5a.img
curl -fsSL -o m5a/avbtool.py https://raw.githubusercontent.com/LineageOS/android_external_avb/5b9967317241775cdf985c9236741ac4243de420/avbtool.py
python3 m5a/avbtool.py add_hash_footer --image $top/out/boot-mainline-m5a.img --partition_name boot --partition_size 67108864
xz -T0 -9 -f $top/out/boot-mainline-m5a.img
cp arch/arm64/boot/dts/sprd/ums9230-freeyond-m5a.dtb System.map $top/out/
cp .config $top/out/config
ls -l $top/out
