#!/bin/bash -e

RK_SCRIPTS_DIR="${RK_SCRIPTS_DIR:-$(dirname "$(realpath "$0")")}"
RK_SDK_DIR="${RK_SDK_DIR:-$(realpath "$RK_SCRIPTS_DIR/../../../..")}"
if [ -n "$1" ]; then
	UEFI_DIR="$1"
else
	case "${RK_UEFI_SRC_DIR:-uefi}" in
		/*) UEFI_DIR="$RK_UEFI_SRC_DIR" ;;
		*) UEFI_DIR="$RK_SDK_DIR/${RK_UEFI_SRC_DIR:-uefi}" ;;
	esac
fi

"$RK_SCRIPTS_DIR/check-package.sh" python3 python3 python3
"$RK_SCRIPTS_DIR/check-package.sh" acpica-tools iasl acpica-tools
"$RK_SCRIPTS_DIR/check-package.sh" device-tree-compiler dtc device-tree-compiler

if ! python3 -c "import elftools" >/dev/null 2>&1; then
	echo -e "\e[35m"
	echo "Your python3-pyelftools module is missing for UEFI"
	echo "Please install it:"
	echo "sudo apt-get install python3-pyelftools"
	echo -e "\e[0m"
	exit 1
fi

if [ ! -r /usr/include/uuid/uuid.h ]; then
	echo -e "\e[35m"
	echo "Your uuid-dev header (/usr/include/uuid/uuid.h) is missing for UEFI"
	echo "Please install it:"
	echo "sudo apt-get install uuid-dev"
	echo -e "\e[0m"
	exit 1
fi

if [ ! -x "$UEFI_DIR/build.sh" ]; then
	echo -e "\e[35m"
	echo "UEFI (EDK2) source not found at: $UEFI_DIR"
	echo "Please clone it with submodules:"
	echo "  git clone --recursive https://github.com/LemonFan-maker/edk2-rk3588-lubancat4.git \"$UEFI_DIR\""
	echo "Or configure RK_UEFI_SRC_DIR in menuconfig."
	echo -e "\e[0m"
	exit 1
fi

if [ ! -f "$UEFI_DIR/edk2/edksetup.sh" ] || \
	[ ! -d "$UEFI_DIR/misc/rkbin/RKBOOT" ] || \
	[ ! -d "$UEFI_DIR/edk2-platforms/Features" ] || \
	[ ! -f "$UEFI_DIR/arm-trusted-firmware/Makefile" ]; then
	echo -e "\e[35m"
	echo "UEFI (EDK2) submodules are not initialized in: $UEFI_DIR"
	echo "Please initialize them:"
	echo "  git -C \"$UEFI_DIR\" submodule update --init --recursive"
	echo -e "\e[0m"
	exit 1
fi
