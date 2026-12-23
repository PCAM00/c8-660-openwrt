#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# C8-660 (NRadio, MT7981BA + MT7976CN + MT7531AE) diy part 1
# Runs AFTER feeds update, BEFORE make defconfig / make.
# Adds the device DTS, image definition, board.d network/led hooks.
# Idempotent: safe to run repeatedly.
# ---------------------------------------------------------------------------
set -euo pipefail

OPENWRT="${OPENWRT:-$GITHUB_WORKSPACE/openwrt}"
SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DTS_SRC="$SRC_DIR/files/dts/mt7981b-nradio-c8-660.dts"

echo "=== [diy-part1] C8-660 device integration ==="

# ---------------------------------------------------------------------------
# 0) Third-party packages (aurora theme + bandix traffic monitor)
#    Cloned straight into package/ (same approach as the X1 Pro build repo)
# ---------------------------------------------------------------------------
for repo in luci-theme-aurora luci-app-aurora-config luci-app-bandix openwrt-bandix; do
  if [ -d "$OPENWRT/package/$repo" ]; then
    echo "  -> $repo already exists, skipping clone"
  else
    case "$repo" in
      luci-theme-aurora)      url="https://github.com/eamonxg/luci-theme-aurora" ;;
      luci-app-aurora-config) url="https://github.com/eamonxg/luci-app-aurora-config" ;;
      luci-app-bandix)        url="https://github.com/timsaya/luci-app-bandix" ;;
      openwrt-bandix)         url="https://github.com/timsaya/openwrt-bandix" ;;
    esac
    git clone --depth=1 "$url" "$OPENWRT/package/$repo"
  fi
done
echo "  -> aurora / bandix packages cloned"

# bandix Makefile: zoneinfo-all -> zoneinfo-asia (zoneinfo-asia is enabled in .config)
BANDIX_MK="$OPENWRT/package/openwrt-bandix/openwrt-bandix/Makefile"
if [ -f "$BANDIX_MK" ] && grep -q 'zoneinfo-all' "$BANDIX_MK"; then
  sed -i 's/zoneinfo-all/zoneinfo-asia/g' "$BANDIX_MK"
  echo "  -> bandix Makefile: zoneinfo-all -> zoneinfo-asia"
fi


# ---------------------------------------------------------------------------
# 1) Install the DTS
# ---------------------------------------------------------------------------
DTS_DIR="$OPENWRT/target/linux/mediatek/dts"
DTS_DST="$DTS_DIR/mt7981b-nradio-c8-660.dts"
install -D -m 0644 "$DTS_SRC" "$DTS_DST"
echo "  -> installed $DTS_DST"

# ---------------------------------------------------------------------------
# 2) Register the device in filogic.mk
# ---------------------------------------------------------------------------
FILOGIC_MK="$OPENWRT/target/linux/mediatek/image/filogic.mk"
if grep -q '^define Device/nradio_c8-660$' "$FILOGIC_MK"; then
    echo "  -> Device/nradio_c8-660 already present"
else
    cat >> "$FILOGIC_MK" <<'EOF'

define Device/nradio_c8-660
  DEVICE_VENDOR := NRadio
  DEVICE_MODEL := C8-660
  DEVICE_DTS := mt7981b-nradio-c8-660
  DEVICE_DTS_DIR := ../dts
  DEVICE_PACKAGES := \
	kmod-usb-serial-option kmod-usb-net-cdc-ether kmod-usb-net-qmi-wwan \
	kmod-usb-net-cdc-mbim kmod-usb-net-cdc-ncm kmod-usb-net-rndis \
	kmod-usb-wdm libqmi libmbim uqmi umbim qmi-utils mbim-utils \
	luci-proto-qmi luci-proto-mbim \
	kmod-usb3 automount kmod-mtd-rw \
	kmod-mt_wifi mt7981-wo-firmware
  IMAGE_SIZE := 49152k
  IMAGE/sysupgrade.bin := sysupgrade-tar | append-metadata | check-size
endef
TARGET_DEVICES += nradio_c8-660
EOF
    echo "  -> appended Device/nradio_c8-660 to filogic.mk"
fi

# ---------------------------------------------------------------------------
# 3) board.d/02_network : LAN/WAN + MAC assignment
# ---------------------------------------------------------------------------
NET="$OPENWRT/target/linux/mediatek/filogic/base-files/etc/board.d/02_network"
python3 - "$NET" <<'PY'
import sys
p = sys.argv[1]
s = open(p, encoding='utf-8').read()
if 'nradio,c8-660' in s:
    print("  -> 02_network already patched")
    sys.exit(0)

# case list: add nradio,c8-660 next to the 3-lan + wan group (routerich group)
anchor = '\trouterich,ax3000|\\\n\trouterich,ax3000-ubootmod)\n'
assert anchor in s, "routerich anchor not found"
add = ('\trouterich,ax3000|\\\n'
       '\trouterich,ax3000-ubootmod|\\\n'
       '\tnradio,c8-660)\n')
s = s.replace(anchor, add, 1)

# MAC block: insert before the nradio,c8-668gl case (bdinfo-derived mac)
mac_anchor = '\tnradio,c8-668gl)\n\t\tlan_mac=$(mmc_get_mac_ascii bdinfo "fac_mac ")\n'
assert mac_anchor in s, "mac anchor not found"
mac_add = ('\tnradio,c8-660)\n'
           '\t\tlan_mac=$(mtd_get_mac_binary bdinfo 0x9)\n'
           '\t\twan_mac=$(macaddr_add "$lan_mac" 2)\n'
           '\t\tlabel_mac=$lan_mac\n'
           '\t\t;;\n')
s = s.replace(mac_anchor, mac_add + mac_anchor, 1)

open(p, 'w', encoding='utf-8').write(s)
print("  -> 02_network patched")
PY

# ---------------------------------------------------------------------------
# 4) board.d/01_leds
# ---------------------------------------------------------------------------
LEDS="$OPENWRT/target/linux/mediatek/filogic/base-files/etc/board.d/01_leds"
if grep -q 'nradio,c8-660)' "$LEDS"; then
    echo "  -> 01_leds already patched"
else
    python3 - "$LEDS" <<'PY'
import sys
p = sys.argv[1]
s = open(p, encoding='utf-8').read()
anchor = '\nnradio,c8-668gl)\n'
if anchor not in s:
    print("  -> 01_leds anchor missing, skip")
    sys.exit(0)
add = ('\nnradio,c8-660)\n'
       '\tucidef_set_led_netdev "wifi" "WIFI" "green:wlan" "phy1-ap0" "link"\n'
       '\tucidef_set_led_netdev "5g" "5G" "green:indicator-0" "eth1" "link"\n'
       '\t;;\n')
s = s.replace(anchor, add + anchor[1:], 1)
open(p, 'w', encoding='utf-8').write(s)
print("  -> 01_leds patched")
PY
fi

echo "=== [diy-part1] done ==="
