#!/usr/bin/env bash
set -euo pipefail


DEFAULT_TARGET="./openwrt/files/etc/uci-defaults/95_network_custom_setting"

TARGET_FILE="$DEFAULT_TARGET"
NEW_IP=""
NEW_SSID=""
NEW_KEY=""
NEW_GW_IP=""
NEW_HOSTNAME=""

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
RED='\033[0;31m'
NC='\033[0m'

usage() {
  cat <<EOF
Usage: $(basename "$0") [options]

Options:
  --ip <ip>           Set Mesh Interface IP (gateway: this is the gateway IP, e.g. 192.168.100.1)
  --ssid <name>       Set Mesh ID / SSID
  --key <password>    Set Mesh Key / Password
  --gw-ip <ip>        (bridge only) Gateway meshif IP (default: .1 of --ip)
  --hostname <name>   Hostname (default: openwrt-<gateway|bridge>-<last octet of IP>)
  --target <file>     Path to the target file (default: $DEFAULT_TARGET)
  -h, --help          Show help

The build mode (gateway/bridge) is read from 'is_bridge=' in the target file,
which 2_copy_config.sh injects. Run 2_copy_config.sh first.
EOF
}

warn()   { echo -e "${YELLOW}Warning: $*${NC}"; }
notice() { echo -e "${BLUE}Notice: $*${NC}"; }
die()    { echo -e "${RED}Error: $*${NC}"; exit 1; }

is_ipv4() {
  local ip="$1" o
  [[ "$ip" =~ ^([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})$ ]] || return 1
  for o in "${BASH_REMATCH[@]:1}"; do
    (( 10#$o <= 255 )) || return 1
  done
}

is_hostname() {
  local h="$1"
  [[ ${#h} -ge 1 && ${#h} -le 63 ]] || return 1
  [[ "$h" =~ ^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?$ ]]
}

# reads "name='value'" (or name=value) at line start from the target file
get_var() {
  grep -m1 "^$1=" "$TARGET_FILE" | sed -e "s/^$1=//" -e "s/^'\(.*\)'\$/\1/" || true
}


while [[ $# -gt 0 ]]; do
  case "$1" in
    --ip) NEW_IP="$2"; shift 2 ;;
    --ssid) NEW_SSID="$2"; shift 2 ;;
    --key) NEW_KEY="$2"; shift 2 ;;
    --gw-ip) NEW_GW_IP="$2"; shift 2 ;;
    --hostname) NEW_HOSTNAME="$2"; shift 2 ;;
    --target) TARGET_FILE="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1"; usage; exit 1 ;;
  esac
done

if [[ ! -f "$TARGET_FILE" ]]; then
  echo -e "${YELLOW}Error: Target file not found at: $TARGET_FILE${NC}"
  echo "Please check the path or use --target to specify the location."
  exit 1
fi

echo -e "${GREEN}Target File: $TARGET_FILE${NC}"

IS_BRIDGE="$(get_var is_bridge)"
if [[ "$IS_BRIDGE" == "1" ]]; then
  ROLE="bridge"
else
  ROLE="gateway"
fi
echo -e "Build role:   ${BLUE}${ROLE}${NC} (is_bridge=${IS_BRIDGE:-?})"

CUR_IP=$(grep "network.meshif.ipaddr=" "$TARGET_FILE" | head -n 1 | sed -n "s/.*ipaddr='\([^']*\)'.*/\1/p" || true)
CUR_GW_IP="$(get_var mesh_gw_ip)"
CUR_HOSTNAME="$(get_var custom_hostname)"

if [[ -z "$NEW_IP" && -z "$NEW_SSID" && -z "$NEW_KEY" && -z "$NEW_GW_IP" && -z "$NEW_HOSTNAME" ]]; then


  CUR_SSID=$(grep "wireless.wmesh.mesh_id=" "$TARGET_FILE" | head -n 1 | sed -n "s/.*mesh_id='\([^']*\)'.*/\1/p" || true)

  CUR_KEY=$(grep "wireless.wmesh.key=" "$TARGET_FILE" | head -n 1 | sed -n "s/.*key='\([^']*\)'.*/\1/p" || true)

  echo "------------------------------------------------"
  echo "Interactive Mode: Press Enter without value to keep the current value."
  echo "------------------------------------------------"

  # IP 입력
  echo -e "Current IP:   ${BLUE}${CUR_IP:-Unknown}${NC}"
  if [[ "$ROLE" == "gateway" ]]; then
    echo "  (gateway: this IP is the gateway IP for bridges, convention: x.x.x.1)"
  fi
  read -p "Enter New IP: " INPUT_IP
  [[ -n "$INPUT_IP" ]] && NEW_IP="$INPUT_IP"
  echo ""

  # SSID 입력
  echo -e "Current SSID: ${BLUE}${CUR_SSID:-Unknown}${NC}"
  read -p "Enter New SSID: " INPUT_SSID
  [[ -n "$INPUT_SSID" ]] && NEW_SSID="$INPUT_SSID"
  echo ""

  # Key 입력
  echo -e "Current Key:  ${BLUE}${CUR_KEY:-Unknown}${NC}"
  read -p "Enter New Key: " INPUT_KEY
  [[ -n "$INPUT_KEY" ]] && NEW_KEY="$INPUT_KEY"
  echo ""

  EFF_IP="${NEW_IP:-$CUR_IP}"

  # Gateway IP 입력 (bridge만)
  if [[ "$ROLE" == "bridge" ]]; then
    DEF_GW_IP="${CUR_GW_IP:-${EFF_IP%.*}.1}"
    echo -e "Gateway IP:   ${BLUE}${DEF_GW_IP}${NC}"
    read -p "Enter Gateway IP (Enter = keep): " INPUT_GW_IP
    NEW_GW_IP="${INPUT_GW_IP:-$DEF_GW_IP}"
    echo ""
  fi

  # Hostname 입력
  AUTO_HOSTNAME="openwrt-${ROLE}-${EFF_IP##*.}"
  echo -e "Hostname:     ${BLUE}${CUR_HOSTNAME:-${AUTO_HOSTNAME} (auto)}${NC}"
  read -p "Enter Hostname (Enter = keep): " INPUT_HOSTNAME
  [[ -n "$INPUT_HOSTNAME" ]] && NEW_HOSTNAME="$INPUT_HOSTNAME"
  echo "------------------------------------------------"
fi

EFF_IP="${NEW_IP:-$CUR_IP}"

# ---- validation ----
if [[ -n "$NEW_IP" ]] && ! is_ipv4 "$NEW_IP"; then
  die "invalid IP: '$NEW_IP'"
fi

if [[ "$ROLE" == "bridge" ]]; then
  # 지정하지 않았으면 기존 값, 그것도 없으면 같은 대역의 .1
  if [[ -z "$NEW_GW_IP" && -z "$CUR_GW_IP" ]]; then
    NEW_GW_IP="${EFF_IP%.*}.1"
    notice "gateway IP not given; using default ${NEW_GW_IP}"
  fi
  EFF_GW_IP="${NEW_GW_IP:-$CUR_GW_IP}"
  is_ipv4 "$EFF_GW_IP" || die "invalid gateway IP: '$EFF_GW_IP'"
  if [[ "$EFF_GW_IP" == "$EFF_IP" ]]; then
    warn "gateway IP equals this bridge's IP ($EFF_IP). The bridge will have no route to the internet."
  elif [[ "${EFF_GW_IP%.*}" != "${EFF_IP%.*}" ]]; then
    warn "gateway IP $EFF_GW_IP is not in the same /24 as $EFF_IP."
  fi
else
  if [[ -n "$NEW_GW_IP" ]]; then
    notice "--gw-ip is ignored for a gateway build (gateway IP = its own IP ${EFF_IP})."
    NEW_GW_IP=""
  fi
  if [[ "${EFF_IP##*.}" != "1" ]]; then
    notice "gateway IP ${EFF_IP} does not end with .1 (convention). Bridges default to .1; give them --gw-ip ${EFF_IP}."
  fi
fi

if [[ -n "$NEW_HOSTNAME" ]] && ! is_hostname "$NEW_HOSTNAME"; then
  die "invalid hostname '$NEW_HOSTNAME' (letters, digits, '-' only; max 63; no leading/trailing '-')"
fi


CHANGED=0

if [[ -n "$NEW_IP" ]]; then
  echo "Updating IP to: $NEW_IP"
  sed -i "s|uci -q set network.meshif.ipaddr='.*'|uci -q set network.meshif.ipaddr='$NEW_IP'|g" "$TARGET_FILE"
  CHANGED=1
fi

if [[ -n "$NEW_SSID" ]]; then
  echo "Updating SSID to: $NEW_SSID"
  sed -i "s|uci -q set wireless.wmesh.mesh_id='.*'|uci -q set wireless.wmesh.mesh_id='$NEW_SSID'|g" "$TARGET_FILE"
  CHANGED=1
fi

if [[ -n "$NEW_KEY" ]]; then
  echo "Updating Key to: $NEW_KEY"
  sed -i "s|uci -q set wireless.wmesh.key='.*'|uci -q set wireless.wmesh.key='$NEW_KEY'|g" "$TARGET_FILE"
  CHANGED=1
fi

if [[ -n "$NEW_GW_IP" ]]; then
  echo "Updating Gateway IP to: $NEW_GW_IP"
  sed -i "s|^mesh_gw_ip=.*|mesh_gw_ip='$NEW_GW_IP'|" "$TARGET_FILE"
  CHANGED=1
fi

if [[ -n "$NEW_HOSTNAME" ]]; then
  echo "Updating Hostname to: $NEW_HOSTNAME"
  sed -i "s|^custom_hostname=.*|custom_hostname='$NEW_HOSTNAME'|" "$TARGET_FILE"
  CHANGED=1
fi

FINAL_HOSTNAME="$(get_var custom_hostname)"
echo -e "Result: role=${BLUE}${ROLE}${NC} ip=${BLUE}${EFF_IP}${NC}" \
  "gw_ip=${BLUE}$( [[ "$ROLE" == "bridge" ]] && get_var mesh_gw_ip || echo "$EFF_IP" )${NC}" \
  "hostname=${BLUE}${FINAL_HOSTNAME:-openwrt-${ROLE}-${EFF_IP##*.} (auto)}${NC}"

if [[ "$CHANGED" -eq 1 ]]; then
  echo -e "${GREEN}Configuration updated successfully.${NC}"
else
  echo -e "${YELLOW}No changes were made (Values kept as is).${NC}"
fi
