# NRadio C8-660 — ImmortalWrt (闭源 MTK WiFi 驱动)

[![Build](https://github.com/PCAM00/c8-660-openwrt/actions/workflows/build.yml/badge.svg)](https://github.com/PCAM00/c8-660-openwrt/actions/workflows/build.yml)

针对 **NRadio C8-660**（MT7981BA + MT7976CN + MT7531AE + RG200U-CN 5G 模组）的 ImmortalWrt 固件，
走 GitHub Actions 云端编译，使用 **MTK 闭源 WiFi 驱动**（`kmod-mt_wifi`）。

## 硬件

| 项目 | 规格 |
|---|---|
| SoC | MediaTek MT7981BA (2× Cortex-A53) |
| 无线 | MT7976CN (Wi-Fi 6, DBDC) |
| 交换芯片 | MT7531AE (1 WAN + 3 LAN, 到 CPU 走 2500base-x) |
| 内存 | 256 MiB |
| Flash | SPI-NAND (UBI 分区 @0x580000, 0x1da80000) |
| 5G 模组 | RG200U-CN (USB) |
| 串口 | ttyS0 115200n8 |

## 编译底座

- 源码：`padavanonly/immortalwrt-mt798x-6.6` 分支 `openwrt-24.10-6.6`
  （带 MTK 闭源 WiFi 驱动的 immortalwrt 派生版，和之前 X1 Pro 用的是同一套）
- 设备 profile：`nradio_c8-660`（本仓库补丁注入）
- 配置：`config/c8-660.config`（沿用 X1 Pro 的插件清单 + 闭源 WiFi 选项）

## 仓库结构

```
.
├── .github/workflows/build.yml   # 云端编译 workflow
├── config/c8-660.config          # .config（设备 profile + 插件清单）
├── files/dts/mt7981b-nradio-c8-660.dts   # 设备 DTS
├── diy-part1.sh                  # 打补丁：DTS/filogic.mk/02_network/01_leds
└── diy-part2.sh                  # 编译期修正（Rust、日期、profile 断言）
```

## 怎么编译

就一个动作：**打开上方的 Actions 页 → 点 "Build ImmortalWrt CLI (NRadio C8-660)" → Run workflow → 选 main → 点 Run**。

跑完后到该次运行页面底部的 **Artifacts** 下载 `immortalwrt-c8-660-N` 压缩包，
里面是 `sysupgrade.bin` 等固件文件。

也可以在本地跑（需要有 linux + 30G 空闲磁盘）：
```bash
git clone --depth=1 -b openwrt-24.10-6.6 \
  https://github.com/padavanonly/immortalwrt-mt798x-6.6 openwrt
export OPENWRT=$PWD/openwrt
bash diy-part1.sh
cp config/c8-660.config $OPENWRT/.config
make -C $OPENWRT defconfig
bash diy-part2.sh
make -C $OPENWRT -j$(nproc)
```

## 刷入

- 用 `sysupgrade.bin`（sysupgrade-tar 格式），在 ImmortalWrt/LuCI 里直接刷，或命令行：
  ```sh
  sysupgrade -n ImmortalWrt-...-nradio_c8-660-squashfs-sysupgrade.bin
  ```
- 首次从原厂固件刷入请先确认已换到支持 sysupgrade 的 U-Boot（不动 bootloader 的话
  用原厂 Web 刷机的路径见原作者说明）。

## 已选插件（继承自 X1 Pro 配置）

- 主题：`luci-theme-aurora` / `luci-theme-bootstrap`
- 系统：`luci-app-ttyd` `luci-app-autoreboot` `luci-app-wol` `luci-app-firewall`
  `luci-app-package-manager` `luci-app-upnp` `luci-app-wifischedule` `luci-app-wrtbwmon`
- MTK 加速：`luci-app-eqos-mtk` `luci-app-turboacc-mtk` `kmod-mediatek_hnat`
- 无线：`luci-app-mtwifi-cfg`（闭源 mtwifi 配置页）
- 流量监控：`luci-app-bandix` + `luci-theme-aurora` 配置页
- 中文：各 `luci-i18n-*-zh-cn`
- USB / 模组：`kmod-usb-serial-option` `kmod-usb-net-qmi-wwan` `kmod-usb-net-cdc-ether`
  `kmod-usb-net-cdc-mbim` `kmod-usb-net-cdc-ncm` `kmod-usb-net-rndis` `kmod-usb3` `automount`
- `kmod-mtd-rw`（在线改分区/TFTP 刷写用）

## 注意

- 第一版先跑通编译，WiFi 闭源驱动已按 `immortalwrt-mt798x-6.6` 的默认方案启用
  （`kmod-mt_wifi` + `MTK_WIFI_DRIVER` + `MTK_CONNINFRA_APSOC_MT7981`）。
- 5G 模组 RG200U-CN：已编入 QMI/MBIM/USB serial 相关 kmod；拨号需在 LuCI 中
  安装 `luci-proto-qmi` / `qmi-utils` 并配置 APN（如需要可在 config 里追加）。
- 如果编译报错，看 Actions 的 build-log artifact。
