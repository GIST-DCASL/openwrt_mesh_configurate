#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR" && pwd)"

TARGET_DIR="${REPO_ROOT}/openwrt"
CONFIG_FILE="${REPO_ROOT}/diffconfig"
CONFIG_FILE_GIVEN=0
# diffconfig is a local (git-ignored) file. When it is missing and --config is not
# given, this default device config is copied to ./diffconfig first.
DEFAULT_DIFFCONFIG="${REPO_ROOT}/diffconfig_collection/diffconfig_mt300nv2"
FILES_DIR="${REPO_ROOT}/files"

DO_DEFCONFIG=1
BUILD_MODE=""

usage() {
  cat <<EOF
Usage: $(basename "$0") [options]

Options:
  --target <dir>      OpenWrt source directory (default: ./openwrt)
  --config <file>     Path to diffconfig file (default: ./diffconfig)
  --files <dir>       Path to custom files directory (default: ./files)
  --mode <type>       Set build mode explicitly (server|bridge)
  --no-expand         Do NOT run 'make defconfig' after copying config
  -h, --help          Show help
EOF
}

log() {
  echo "[config-setup] $*"
}


while [[ $# -gt 0 ]]; do
  case "$1" in
    --target) TARGET_DIR="$2"; shift 2 ;;
    --config) CONFIG_FILE="$2"; CONFIG_FILE_GIVEN=1; shift 2 ;;
    --files) FILES_DIR="$2"; shift 2 ;;
    --mode) BUILD_MODE="$2"; shift 2 ;;
    --no-expand) DO_DEFCONFIG=0; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1"; usage; exit 1 ;;
  esac
done

if [[ -z "$BUILD_MODE" ]]; then
  echo "========================================"
  echo " Which mode will you choice?(select)"
  echo "========================================"
  select opt in "Server (Main Node)" "Bridge (Mesh Node)"; do
    case $opt in
      "Server (Main Node)")
        BUILD_MODE="server"
        break
        ;;
      "Bridge (Mesh Node)")
        BUILD_MODE="bridge"
        break
        ;;
      *) echo "Invalid Input. Try again." ;;
    esac
  done
fi




log "Selected Mode: $BUILD_MODE"

if [[ ! -d "$TARGET_DIR" ]]; then
  echo "Error: Target directory '$TARGET_DIR' does not exist."
  echo "Please run the clone script first."
  exit 1
fi

if [[ ! -f "$CONFIG_FILE" && "$CONFIG_FILE_GIVEN" -eq 0 ]]; then
  if [[ -f "$DEFAULT_DIFFCONFIG" ]]; then
    log "Notice: '$CONFIG_FILE' not found (it is a local, git-ignored file)."
    log "Notice: using default device config: diffconfig_collection/$(basename "$DEFAULT_DIFFCONFIG")"
    log "Notice: run diffconfig_collection/select_diffconfig.sh to pick another device."
    cp "$DEFAULT_DIFFCONFIG" "$CONFIG_FILE"
  else
    log "Warning: default device config '$DEFAULT_DIFFCONFIG' not found either."
  fi
fi

if [[ -f "$CONFIG_FILE" ]]; then
  log "Found config file: $CONFIG_FILE"
  log "Copying to ${TARGET_DIR}/.config"
  cp "$CONFIG_FILE" "${TARGET_DIR}/.config"


    # ------------------------------------------------------------
  # Apply additional diffconfigs: "<CONFIG_FILE>.*" (e.g., diffconfig.*)
  # Later files override earlier ones (overlay semantics)
  # ------------------------------------------------------------
  shopt -s nullglob
  EXTRA_CONFIGS=( "${CONFIG_FILE}".* )
  shopt -u nullglob

  if (( ${#EXTRA_CONFIGS[@]} > 0 )); then
    # deterministic order
    IFS=$'\n' EXTRA_CONFIGS=($(printf '%s\n' "${EXTRA_CONFIGS[@]}" | sort))
    unset IFS
    log "Found extra diffconfigs:"
    for f in "${EXTRA_CONFIGS[@]}"; do
      log "  - $(basename "$f")"
    done

    for f in "${EXTRA_CONFIGS[@]}"; do
      log "Merging: $(basename "$f")  ->  ${TARGET_DIR}/.config"
      {
        echo ""
        echo "# --- merged from: $(basename "$f") ---"
        # normalize CRLF + allow comments/blank lines in diffconfig.* (ignored)
        sed -e 's/\r$//' \
            -e '/^[[:space:]]*#/d' \
            -e '/^[[:space:]]*$/d' \
            "$f"
      } >> "${TARGET_DIR}/.config"
    done
  else
    log "No extra diffconfigs matching: ${CONFIG_FILE}.*"
  fi

  CURRENT_VERSION=$(grep "^CONFIG_VERSION_NUMBER=" "${TARGET_DIR}/.config" | cut -d'=' -f2 | tr -d '"')

  if [[ -z "$CURRENT_VERSION" ]]; then
    CURRENT_VERSION="SNAPSHOT"
    log "Warning: CONFIG_VERSION_NUMBER not found in diffconfig. Using 'SNAPSHOT'."
  fi

  if [[ "$BUILD_MODE" == "server" ]]; then
    VER_SUFFIX="_ser"
  else
    VER_SUFFIX="_bri"
  fi
  
  NEW_VERSION_STRING="${CURRENT_VERSION}${VER_SUFFIX}"
  log "Update Version: '$CURRENT_VERSION' -> '$NEW_VERSION_STRING'"

  sed -i "/^CONFIG_VERSION_NUMBER=/d" "${TARGET_DIR}/.config"
  echo "CONFIG_VERSION_NUMBER=\"$NEW_VERSION_STRING\"" >> "${TARGET_DIR}/.config"

  if [[ "$DO_DEFCONFIG" -eq 1 ]]; then
    log "Expanding configuration (make defconfig)..."
    (cd "$TARGET_DIR" && make defconfig)
  else
    log "Skipping 'make defconfig' as requested."
  fi
else
  log "Warning: Config file '$CONFIG_FILE' not found. Skipping config setup."
fi


if [[ -d "$FILES_DIR" ]]; then
  log "Found files directory: $FILES_DIR"
  DEST_FILES_DIR="${TARGET_DIR}/files"
  
  if [[ -d "$DEST_FILES_DIR" ]]; then
    log "Cleaning up existing overlay: $DEST_FILES_DIR"
    rm -rf "$DEST_FILES_DIR"
  fi
  
  log "Applying overlay to $DEST_FILES_DIR..."
  mkdir -p "$DEST_FILES_DIR"
  
  log "Copying files using rsync..."
  rsync -av "${FILES_DIR}/" "${DEST_FILES_DIR}/"


  if [[ "$BUILD_MODE" == "bridge" ]]; then
      SRC_RC_BRIDGE="${DEST_FILES_DIR}/usr/rc.local.bridge"
      DEST_RC_LOCAL="${DEST_FILES_DIR}/etc/rc.local"

      if [[ -f "$SRC_RC_BRIDGE" ]]; then
          log "Bridge Mode Detected: Overwriting rc.local with rc.local.bridge..."
          

          mv "$SRC_RC_BRIDGE" "$DEST_RC_LOCAL"
          

          chmod 755 "$DEST_RC_LOCAL"
          
          log "  -> Success: /etc/rc.local replaced."
      else
          log "Warning: Bridge mode selected but '${SRC_RC_BRIDGE}' not found."
      fi
  fi

  CUSTOM_SCRIPT="${DEST_FILES_DIR}/etc/uci-defaults/95_network_custom_setting"
  
  if [[ -f "$CUSTOM_SCRIPT" ]]; then
      if [[ "$BUILD_MODE" == "bridge" ]]; then
          BRIDGE_VAL="1"
      else
          BRIDGE_VAL="0"
      fi

      # DEPRECATED(261201): is_bridge 주입 — 대체: role(gateway|bridge) 직접 주입 → 95가 /etc/config/meshnode에 기록,
      #   제거 조건: 95와 이 스크립트가 role을 직접 주고받도록 바뀐 뒤. 현재는 role의 유일한 입력이므로 그대로 사용.
      log "Injecting mode into script: is_bridge=${BRIDGE_VAL}"
      sed -i "s/^is_bridge=[0-9]\+/is_bridge=${BRIDGE_VAL}/" "$CUSTOM_SCRIPT"
      
  else
      log "Warning: '${CUSTOM_SCRIPT}' not found. Skipping variable injection."
  fi

else
  log "Warning: Files directory '$FILES_DIR' not found. Skipping overlay."
fi

log "Configuration setup complete (Mode: $BUILD_MODE)."
