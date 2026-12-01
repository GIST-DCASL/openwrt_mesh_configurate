# openwrt_mesh_configurate


## English
Mesh network configure on boot.

Tested Environment : Ubuntu 22.04

- Automatically download, install, configurate toolchain to build ad-hoc module firmware
- Tested device : GL-MT300NV2(default), Omega Onion2P, GL-AR300M16-Ext(Beta)
- Execute `0_main_launcher.sh` to do all procedure. If something's wrong, you can use each step's script manually. 
- Procedure(Manual) : `1_clone_openwrt_22035_github.sh` > `2_copy_config.sh` > `3_customize_mesh.sh` > `4_build_firmware.sh`

- Note: folder or file with `secret` or `private` will not affected to git. This is for user's private modification. 
- `diffconfig` is a local file (git-ignored). Pick one with `diffconfig_collection/select_diffconfig.sh`. If it is missing, `2_copy_config.sh` copies `diffconfig_collection/diffconfig_mt300nv2`.
- Roles: `Server (Main Node)` in `2_copy_config.sh` builds the **gateway**, `Bridge (Mesh Node)` builds a **bridge**. One gateway per mesh; build each device separately.
- `3_customize_mesh.sh` options: `--ip`, `--ssid`, `--key`, `--gw-ip` (bridge only, default `.1` of `--ip`), `--hostname` (default `openwrt-<gateway|bridge>-<last octet>`). In `0_main_launcher.sh`: `MESH_GW_IP`, `MESH_HOSTNAME`.
- On first boot the node writes `/etc/config/meshnode` (`role`, `node_id`, `mesh_ip`, `gw_ip`, `hostname`) and sets the hostname shown in LuCI.

## Korean
ad-hoc 모듈 펌웨어를 다운로드, 설치, 구성하기 위한 자동화 스크립트입니다.

테스트된 환경 : Ubuntu 22.04

- 자동으로 openwrt 다운로드, mesh 디바이스 설정을 위한 변동사항 적용을 진행합니다.
- Tested Device : GL-MT300Nv2(기본), Omega Onion2P, GL-AR300M16-Ext(Beta)
- `0_main_launcher.sh` 를 실행하면 자동으로 진행됩니다. 잘못될 경우, 수동으로 일부 과정을 단계적으로 실행할 수 있습니다.
- 수동 순서 : `1_clone_openwrt_22035_github.sh` > `2_copy_config.sh` > `3_customize_mesh.sh` > `4_build_firmware.sh`

- 참고: `secret` 이나 `private` 를 포함한 파일 및 폴더는 git 동기화에 영향을 안받습니다. 이는 개인이 필요한 개조를 하기 위함입니다.
- `diffconfig`는 로컬 파일입니다(git 추적 안 함). `diffconfig_collection/select_diffconfig.sh`로 장비를 고릅니다. 파일이 없으면 `2_copy_config.sh`가 `diffconfig_collection/diffconfig_mt300nv2`를 복사해 씁니다.
- 역할: `2_copy_config.sh`의 `Server (Main Node)`는 **gateway**, `Bridge (Mesh Node)`는 **bridge**를 만듭니다. gateway는 메시당 1대이며, 장비마다 따로 빌드합니다.
- `3_customize_mesh.sh` 옵션: `--ip`, `--ssid`, `--key`, `--gw-ip`(bridge만, 기본값은 `--ip`의 `.1`), `--hostname`(기본값 `openwrt-<gateway|bridge>-<IP 끝자리>`). `0_main_launcher.sh`에서는 `MESH_GW_IP`, `MESH_HOSTNAME`으로 지정합니다.
- 첫 부팅 때 `/etc/config/meshnode`(`role`, `node_id`, `mesh_ip`, `gw_ip`, `hostname`)를 기록하고, LuCI에 보이는 hostname을 설정합니다.
