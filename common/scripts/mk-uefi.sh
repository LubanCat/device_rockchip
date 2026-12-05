#!/bin/bash -e

resolve_uefi_dir()
{
	local SRC="${RK_UEFI_SRC_DIR:-uefi}"
	case "$SRC" in
		/*) echo "$SRC" ;;
		*) echo "$RK_SDK_DIR/$SRC" ;;
	esac
}

check_uefi_layout()
{
	[ "$RK_LOADER_UEFI" ] || return 0
	[ -z "$DRY_RUN" ] || return 0

	if [ "$RK_KERNEL_EXTBOOT" = "y" ]; then
		warning "RK_KERNEL_EXTBOOT is enabled with RK_LOADER_UEFI: extboot generates a U-Boot ext2 boot.img, not a UEFI FAT32 ESP."
	fi

	if [ "$RK_PARAMETER" ]; then
		local UBOOT_START UBOOT_SIZE_KB
		UBOOT_START="$(rk_partition_start uboot || true)"
		UBOOT_SIZE_KB="$(rk_partition_size_kb uboot || echo 0)"
		if [ "$UBOOT_START" != "0x00000800" ]; then
			error "UEFI (EDK2) requires 'uboot' partition at 0x00000800 (1 MiB) for FIT/NVRAM alignment!"
			error "Current RK_PARAMETER=$RK_PARAMETER has uboot at '${UBOOT_START:-<missing>}'."
			error "Please set RK_PARAMETER=\"parameter-uefi.txt\" (or select rockchip_uefi_defconfig)."
			return 1
		fi
		if [ "$UBOOT_SIZE_KB" -ne 0 ] && [ "$UBOOT_SIZE_KB" -lt 8192 ]; then
			error "UEFI (EDK2) requires 'uboot' partition size >= 8 MiB (8192 KiB) to cover FIT + NVRAM (0x7C0000..0x7F0000)!"
			error "Current RK_PARAMETER=$RK_PARAMETER has uboot size ${UBOOT_SIZE_KB} KiB."
			return 1
		fi
	fi
}

build_uefi()
{
	local UEFI_DIR UEFI_DEVICE UEFI_RELEASE UEFI_OPEN_TFA UEFI_OUTDIR
	UEFI_DIR="$(resolve_uefi_dir)"
	UEFI_DEVICE="${RK_UEFI_DEVICE:-lbc-4}"
	UEFI_DEVICE="${UEFI_DEVICE,,}"
	UEFI_RELEASE="${RK_UEFI_RELEASE_TYPE:-RELEASE}"
	if [ "$RK_LOADER_UEFI" ]; then
		UEFI_OPEN_TFA="$([ "$RK_UEFI_OPEN_TFA" = "y" ] && echo 1 || echo 0)"
	else
		UEFI_OPEN_TFA=1
	fi
	UEFI_OUTDIR="$RK_OUTDIR/uefi"

	if [ -z "$DRY_RUN" ]; then
		check_uefi_layout
		"$RK_SCRIPTS_DIR/check-uefi.sh" "$UEFI_DIR"
	fi

	local UEFI_CMD=(
		"$UEFI_DIR/build.sh"
		-d "$UEFI_DEVICE"
		-r "$UEFI_RELEASE"
		-o "$UEFI_OUTDIR"
		--open-tfa "$UEFI_OPEN_TFA"
	)
	if [ -n "$RK_UEFI_EXTRA_FLAGS" ]; then
		UEFI_CMD+=(--edk2-flags "$RK_UEFI_EXTRA_FLAGS")
	fi

	if [ "$DRY_RUN" ]; then
		notice "CROSS_COMPILE=\"$RK_UEFI_TOOLCHAIN\" ${UEFI_CMD[*]}"
		return 0
	fi

	notice "+ CROSS_COMPILE=\"$RK_UEFI_TOOLCHAIN\" ${UEFI_CMD[*]}"
	CROSS_COMPILE="$RK_UEFI_TOOLCHAIN" "${UEFI_CMD[@]}"

	mkdir -p "$RK_FIRMWARE_DIR"
	ln -rsf "$UEFI_OUTDIR/RK3588_NOR_FLASH.img" "$RK_FIRMWARE_DIR/"
	ln -rsf "$UEFI_OUTDIR/${UEFI_DEVICE}_EFI.itb" "$RK_FIRMWARE_DIR/"
	ln -rsf "$UEFI_OUTDIR/idblock.bin" "$RK_FIRMWARE_DIR/"

	if [ "$RK_LOADER_UEFI" ]; then
		ln -rsf "$UEFI_OUTDIR/${UEFI_DEVICE}_EFI.itb" \
			"$RK_FIRMWARE_DIR/uboot.img"
		if [ -r "$UEFI_OUTDIR/MiniLoaderAll.bin" ]; then
			ln -rsf "$UEFI_OUTDIR/MiniLoaderAll.bin" \
				"$RK_FIRMWARE_DIR/MiniLoaderAll.bin"
		fi
	fi
}

# Hooks

usage_hook()
{
	usage_oneline "uefi[:dry-run]" "build UEFI (EDK2) firmware"
}

clean_hook()
{
	rm -rf "$RK_OUTDIR/uefi"
	rm -f "$RK_FIRMWARE_DIR/RK3588_NOR_FLASH.img"
	rm -f "$RK_FIRMWARE_DIR"/*_EFI.itb
	rm -f "$RK_FIRMWARE_DIR/idblock.bin"

	if [ "$RK_LOADER_UEFI" ]; then
		rm -f "$RK_FIRMWARE_DIR/uboot.img"
		rm -f "$RK_FIRMWARE_DIR/MiniLoaderAll.bin"
	fi
}

BUILD_CMDS="uefi"
build_hook()
{
	RK_UEFI_TOOLCHAIN="$(get_toolchain UEFI arm64)"
	if [ -z "$RK_UEFI_TOOLCHAIN" ] && [ "$(uname -m)" != "aarch64" ]; then
		error "No GCC toolchain found for UEFI (arm64)!"
		exit 1
	fi

	message "Toolchain for UEFI (EDK2):"
	message "${RK_UEFI_TOOLCHAIN:-gcc}"
	echo

	if [ "$DRY_RUN" ]; then
		notice "Commands of building UEFI:"
	else
		message "=========================================="
		message "          Start building UEFI"
		message "=========================================="
	fi

	build_uefi

	if [ -z "$DRY_RUN" ]; then
		finish_build build_uefi
	fi
}

build_hook_dry()
{
	DRY_RUN=1 build_hook $@
}

source "${RK_BUILD_HELPER:-$(dirname "$(realpath "$0")")/build-helper}"

build_hook $@
