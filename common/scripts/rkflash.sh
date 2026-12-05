#!/bin/bash

COMMON_DIR=$(cd "$(dirname "$(realpath "$0")")/.."; pwd)
SDK_DIR=$(realpath $COMMON_DIR/../../..)
UPGRADETOOL=${UPGRADETOOL:-$SDK_DIR/tools/linux/Linux_Upgrade_Tool/Linux_Upgrade_Tool/upgrade_tool}
ROCKDEV_DIR=$SDK_DIR/rockdev
LOADER=$ROCKDEV_DIR/MiniLoaderAll.bin
PARAMETER=$ROCKDEV_DIR/parameter.txt
UBOOT=$ROCKDEV_DIR/uboot.img
IDBLOCK=$ROCKDEV_DIR/idblock.bin
UEFI_RAW=$ROCKDEV_DIR/RK3588_NOR_FLASH.img
TRUST=$ROCKDEV_DIR/trust.img
BOOT=$ROCKDEV_DIR/boot.img
RECOVERY=$ROCKDEV_DIR/recovery.img
OEM=$ROCKDEV_DIR/oem.img
MISC=$ROCKDEV_DIR/misc.img
ROOTFS=$ROCKDEV_DIR/rootfs.img
USERDATA=$ROCKDEV_DIR/userdata.img
UPDATE=$ROCKDEV_DIR/update.img

if [ ! -n "$1" ];then
echo "flash all images as default"
FLASH_TYPE=all
else
FLASH_TYPE="$1"
fi

if [ $FLASH_TYPE = all ]
then
	$UPGRADETOOL ul -noreset $LOADER
	$UPGRADETOOL di -p $PARAMETER
	$UPGRADETOOL di -uboot $UBOOT
	$UPGRADETOOL di -trust $TRUST
	$UPGRADETOOL di -b $BOOT
	$UPGRADETOOL di -r $RECOVERY
	$UPGRADETOOL di -m $MISC
	$UPGRADETOOL di -oem $OEM
	$UPGRADETOOL di -userdata $USERDATA
	$UPGRADETOOL di -rootfs $ROOTFS
	$UPGRADETOOL rd
fi

if [ $FLASH_TYPE = tb ]
then
	$UPGRADETOOL ul -noreset $LOADER
	$UPGRADETOOL di -p $PARAMETER
	$UPGRADETOOL di -uboot $UBOOT
	$UPGRADETOOL di -b $BOOT
	$UPGRADETOOL rd
fi

if [ $FLASH_TYPE = norecovery ]; then
	$UPGRADETOOL ul -noreset $LOADER
	$UPGRADETOOL di -p $PARAMETER
	$UPGRADETOOL di -uboot $UBOOT
	$UPGRADETOOL di -trust $TRUST
	$UPGRADETOOL di -b $BOOT
	$UPGRADETOOL di -oem $OEM
	$UPGRADETOOL di -userdata $USERDATA
	$UPGRADETOOL di -rootfs $ROOTFS
fi

if [ $FLASH_TYPE = loader ]
then
	if [ -n "$2" ];then
		LOADER=$2
	fi
	echo "flash loader: $LOADER"
	$UPGRADETOOL ul $LOADER
	exit 0
fi

if [ $FLASH_TYPE = parameter ]
then
	if [ -n "$2" ];then
		PARAMETER=$2
	fi
	echo "flash parameter: $PARAMETER"
	$UPGRADETOOL di -p $PARAMETER
fi

if [ $FLASH_TYPE = resource ]
then
	if [ -n "$2" ];then
		RESOURCE=$2
	fi
	echo "flash resource: $RESOURCE"
	$UPGRADETOOL di -resource $RESOURCE
fi

if [ $FLASH_TYPE = uboot ]
then
	if [ -n "$2" ];then
		UBOOT=$2
	fi
	echo "flash uboot: $UBOOT"
	$UPGRADETOOL di -uboot $UBOOT
fi

if [ $FLASH_TYPE = trust ]
then
	if [ -n "$2" ];then
		TRUST=$2
	fi
	echo "flash trust: $TRUST"
	$UPGRADETOOL di -trust $TRUST
fi

if [ $FLASH_TYPE = boot ]
then
	if [ -n "$2" ];then
		BOOT=$2
	fi
	echo "flash boot: $BOOT"
	$UPGRADETOOL di -b $BOOT
fi

if [ $FLASH_TYPE = recovery ]
then
	if [ -n "$2" ];then
		RECOVERY=$2
	fi
	echo "flash recovery: $RECOVERY"
	$UPGRADETOOL di -r $RECOVERY
fi

if [ $FLASH_TYPE = misc ]
then
	if [ -n "$2" ];then
		MISC=$2
	fi
	echo "flash misc: $MISC"
	$UPGRADETOOL di -misc $MISC
fi

if [ $FLASH_TYPE = oem ]
then
	if [ -n "$2" ];then
		OEM=$2
	fi
	echo "flash oem: $OEM"
	$UPGRADETOOL di -oem $OEM
fi

if [ $FLASH_TYPE = userdata ]
then
	if [ -n "$2" ];then
		USERDATA=$2
	fi
	echo "flash userdata: $USERDATA"
	$UPGRADETOOL di -userdata $USERDATA
fi

if [ $FLASH_TYPE = rootfs ]
then
	if [ -n "$2" ];then
		ROOTFS=$2
	fi
	echo "flash rootfs: $ROOTFS"
	$UPGRADETOOL di -rootfs $ROOTFS
fi

if [ $FLASH_TYPE = update ]
then
	$UPGRADETOOL uf $UPDATE
fi

if [ $FLASH_TYPE = rd ]
then
	$UPGRADETOOL rd
fi

if [ $FLASH_TYPE = erase ]
then
	$UPGRADETOOL EF $LOADER
fi

require_uefi_files()
{
	for f in "$@"; do
		if [ ! -r "$f" ]; then
			echo "ERROR: Missing required UEFI image: $f" >&2
			echo "Please build UEFI first (e.g. ./build.sh rockchip_uefi_defconfig && ./build.sh)." >&2
			exit 1
		fi
	done
}

check_uefi_gpt_partition()
{
	local PL_OUT
	if ! PL_OUT="$("$UPGRADETOOL" pl 2>&1)"; then
		echo "$PL_OUT" >&2
		echo "ERROR: Failed to read GPT partition table from device." >&2
		echo "If flashing a blank eMMC (no GPT yet), use './rkflash.sh uefi-full', './rkflash.sh uefi-raw', or './rkflash.sh uefi --force'." >&2
		exit 1
	fi

	# Parse upgrade_tool 'pl' output:
	#   4-col format: NO  LBA        Size       Name   ("%02d  0x%08x 0x%08x %s")
	#   3-col format: NO  LBA       Name               ("%02d  %08x  %s")
	# Verify 'uboot' starts at 0x800 (1 MiB) and spans at least 0x4000 sectors (8 MiB)
	# without overlapping any other partition in [0x800, 0x4800).
	if ! printf '%s\n' "$PL_OUT" | awk '
		function hex2dec(s,    v, i, c, n) {
			sub(/^0[xX]/, "", s)
			s = tolower(s)
			if (s !~ /^[0-9a-f]+$/) return -1
			v = 0
			n = length(s)
			for (i = 1; i <= n; i++) {
				c = index("0123456789abcdef", substr(s, i, 1)) - 1
				v = v * 16 + c
			}
			return v
		}
		{ gsub(/\r/, "") }
		/^[[:space:]]*[0-9]+[[:space:]]+/ {
			if (NF >= 4) {
				start = hex2dec($2)
				size  = hex2dec($3)
				name  = $4
			} else if (NF == 3) {
				start = hex2dec($2)
				size  = -1
				name  = $3
			} else {
				next
			}
			if (start < 0) next
			if (name == "uboot") {
				uboot_found = 1
				uboot_start = start
				uboot_size  = size
			} else {
				# [2048, 18432) == [0x800, 0x4800) == [1 MiB, 9 MiB)
				if (start >= 2048 && start < 18432) overlap = 1
				if (size > 0 && start < 2048 && (start + size) > 2048) overlap = 1
			}
		}
		END {
			# uboot must start at 0x800 (2048) and span >= 0x4000 (16384) sectors (8 MiB)
			if (!uboot_found || uboot_start != 2048 || overlap) exit 1
			if (uboot_size >= 0 && uboot_size < 16384) exit 1
			exit 0
		}
	'; then
		echo "$PL_OUT" >&2
		echo "ERROR: Refusing to run 'wl 0x800': target GPT does not have a >=8 MiB 'uboot' partition at 0x00000800 (1 MiB)!" >&2
		echo "For a clean eMMC install (overwrites GPT), use './rkflash.sh uefi-full' or './rkflash.sh update'." >&2
		echo "To preserve an existing OS, create an 8 MiB 'uboot' partition at sectors 2048..18431 first, or pass '--force'." >&2
		exit 1
	fi
}

if [ "$FLASH_TYPE" = "uefi" ]
then
	if [ -n "$2" ] && [ "$2" != "--force" ]; then
		echo "ERROR: Unknown argument for uefi: $2 (only '--force' is supported)." >&2
		exit 1
	fi
	require_uefi_files "$LOADER" "$IDBLOCK" "$UBOOT"
	"$UPGRADETOOL" db "$LOADER" || exit 1
	if [ "$2" != "--force" ]; then
		check_uefi_gpt_partition
	fi
	"$UPGRADETOOL" wl 64 "$IDBLOCK" || exit 1
	"$UPGRADETOOL" wl 0x800 "$UBOOT" || exit 1
	"$UPGRADETOOL" rd || exit 1
fi

if [ "$FLASH_TYPE" = "uefi-full" ]
then
	require_uefi_files "$LOADER" "$PARAMETER" "$UBOOT"
	"$UPGRADETOOL" ul "$LOADER" -noreset || exit 1
	"$UPGRADETOOL" di -p "$PARAMETER" || exit 1
	"$UPGRADETOOL" di -uboot "$UBOOT" || exit 1
	"$UPGRADETOOL" rd || exit 1
fi

if [ "$FLASH_TYPE" = "uefi-raw" ]
then
	require_uefi_files "$LOADER" "$UEFI_RAW"
	"$UPGRADETOOL" db "$LOADER" || exit 1
	"$UPGRADETOOL" wl 0 "$UEFI_RAW" || exit 1
	"$UPGRADETOOL" rd || exit 1
fi

