// SPDX-License-Identifier: GPL-2.0
#include <linux/init.h>
#include <linux/kernel.h>
#include <linux/libfdt.h>
#include <linux/sizes.h>
#include <linux/string.h>

#include "m5a_dtb.h"

void __init m5a_handoff(void *lk, int capacity);

static u8 m5a_work[SZ_128K] __initdata __aligned(8);

#define M5A_WIFI_DMA_BASE	0x87500000ULL
#define M5A_WIFI_DMA_END	0x87600000ULL

static void __init m5a_reserve(void *fdt, u64 base, u64 end)
{
	int dst = fdt_path_offset(fdt, "/reserved-memory");
	fdt64_t reg[2];
	char name[32];
	int sub;

	if (dst < 0 || base >= end)
		return;
	snprintf(name, sizeof(name), "lk@%llx", base);
	sub = fdt_add_subnode(fdt, dst, name);
	if (sub < 0)
		return;
	reg[0] = cpu_to_fdt64(base);
	reg[1] = cpu_to_fdt64(end - base);
	fdt_setprop(fdt, sub, "reg", reg, sizeof(reg));
	sub = fdt_subnode_offset(fdt, fdt_path_offset(fdt, "/reserved-memory"), name);
	fdt_setprop_empty(fdt, sub, "no-map");
}

static void __init m5a_copy_reserved(const void *lk, void *fdt)
{
	int parent = fdt_path_offset(lk, "/reserved-memory");
	int node, len, i;
	const fdt32_t *reg;
	u64 base, end;

	if (parent < 0)
		return;

	fdt_for_each_subnode(node, lk, parent) {
		reg = fdt_getprop(lk, node, "reg", &len);
		if (!reg || fdt_getprop(lk, node, "reusable", NULL))
			continue;
		for (i = 0; i + 4 <= len / 4; i += 4) {
			base = (u64)fdt32_to_cpu(reg[i]) << 32 | fdt32_to_cpu(reg[i + 1]);
			end = base + ((u64)fdt32_to_cpu(reg[i + 2]) << 32 | fdt32_to_cpu(reg[i + 3]));
			m5a_reserve(fdt, base, min(end, M5A_WIFI_DMA_BASE));
			m5a_reserve(fdt, max(base, M5A_WIFI_DMA_END), end);
		}
	}
}

static void __init m5a_set_mac(const void *lk, void *fdt)
{
	int src = fdt_path_offset(lk, "/chosen");
	int dst = fdt_path_offset(fdt, "/chosen");
	const char *args, *p;
	u64 hash = 0xcbf29ce484222325ULL;
	u8 mac[6];
	int i;

	if (src < 0 || dst < 0)
		return;
	args = fdt_getprop(lk, src, "bootargs", NULL);
	p = args ? strstr(args, "androidboot.serialno=") : NULL;
	if (!p)
		return;
	for (p = strchr(p, '=') + 1; *p && *p != ' '; p++)
		hash = (hash ^ (u8)*p) * 0x100000001b3ULL;
	mac[0] = 0x02;
	for (i = 1; i < 6; i++)
		mac[i] = hash >> (i * 8);
	fdt_setprop(fdt, dst, "m5a,mac", mac, sizeof(mac));
}

static void __init m5a_set_lcd_name(const void *lk, void *fdt)
{
	int src = fdt_path_offset(lk, "/chosen");
	int dst = fdt_path_offset(fdt, "/chosen");
	const char *args, *p;
	char buf[96];
	int len = 0;

	if (src < 0 || dst < 0)
		return;
	args = fdt_getprop(lk, src, "bootargs", NULL);
	p = args ? strstr(args, "lcd_name=") : NULL;
	if (!p)
		return;
	while (p[len] && p[len] != ' ' && len < sizeof(buf) - 1)
		len++;
	memcpy(buf, p, len);
	buf[len] = '\0';
	fdt_setprop_string(fdt, dst, "bootargs", buf);
}

void __init m5a_handoff(void *lk, int capacity)
{
	void *fdt = m5a_work;
	const void *reg;
	int src, dst, len, i, n;
	u64 addr, size;

	if (!lk || fdt_check_header(lk) ||
	    fdt_node_check_compatible(lk, 0, "sprd,ums9230") ||
	    fdt_open_into(m5a_dtb, fdt, sizeof(m5a_work)))
		return;

	src = fdt_node_offset_by_prop_value(lk, -1, "device_type", "memory", 7);
	dst = fdt_path_offset(fdt, "/memory@80000000");
	if (src < 0 || dst < 0)
		return;
	reg = fdt_getprop(lk, src, "reg", &len);
	if (!reg || fdt_setprop(fdt, dst, "reg", reg, len))
		return;

	m5a_copy_reserved(lk, fdt);
	m5a_set_mac(lk, fdt);
	m5a_set_lcd_name(lk, fdt);

	n = fdt_num_mem_rsv(lk);
	for (i = 0; i < n; i++)
		if (!fdt_get_mem_rsv(lk, i, &addr, &size))
			fdt_add_mem_rsv(fdt, addr, size);

	if (fdt_pack(fdt) || fdt_totalsize(fdt) > capacity)
		return;

	memcpy(lk, fdt, fdt_totalsize(fdt));
}
