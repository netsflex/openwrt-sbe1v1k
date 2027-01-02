# SBE1V1K 的 EFR32MG21

沿用[上游板级方案](https://github.com/openwrt/openwrt/pull/26362)。设备树在启动时释放复位。OpenWrt 镜像不包含 RCP 固件，正常启动和系统升级均不刷写 RCP、不自动绑定。独立构建、人工维护与风险见 [EFR32 升级说明](EFR32-UPGRADE.md)。

`procd` 通过 `efr32` 统一管理 CPCd 和各客户端。CPCd 独占 `/dev/ttyMSM2`，使用 921600 波特、RTS/CTS 和加密会话。只有 root 可以访问套接字目录。CPCd 握手可能复位协处理器，重启整个服务会中断所有无线客户端。

| `/etc/cpcd/rcp-profile` | CPCd | 默认启动的客户端 |
| --- | --- | --- |
| 缺省或 `v3`，原厂 RCP | 4.2.2 | 蓝牙、Thread |
| `v6`，已验证的 2.7.3.0 多协议 RCP | 4.7.1，私有库位于 `/usr/lib/efr32-v6` | 蓝牙、Thread、Zigbee（已安装 `zigbeed` 时） |
| `pending` 或无效 | 暂停 | 无 |

配置必须与芯片实际运行的固件匹配。仅把配置改为 `v6` 无法升级芯片。

- 蓝牙桥通过 `/dev/vhci` 将 CPC 端点 14 注册为 BlueZ 可用的虚拟控制器。不要对物理 UART 运行 `btattach`。
- OTBR 使用 [Silicon Labs CPC 适配层](https://github.com/SiliconLabs/simplicity_sdk/tree/b41bec3ff2485199c1a5a9995b3e649e118c1b8d/protocol/openthread/platform-abstraction/posix) 和 `spinel+cpc`。端点 12 支持原厂单帧及带两字节大端长度前缀的单帧或多帧。Thread 默认用 IID 2，接口为 `wpan0`，骨干接口默认 `br-lan`。
- Zigbeed 8.2.2 在路由器上运行 Zigbee 协议栈，通过同一个 802.15.4 端点使用 IID 1。两个客户端都接收 IID 0 复位通知。如果启用的 Thread 已占用 IID 1，服务会保留 Thread 并记录 Zigbee 暂停的原因。
- Zigbeed 创建本地虚拟串口 `/var/run/zigbeed/ttyZigbeeNCP`，供一个有权限的应用使用 ASH/EZSP。应用发送 ASH 复位时能继续使用同一连接。进程退出后由 `procd` 重新拉起，应用需要重新打开串口。服务不自动创建 Zigbee 网络、开放配对或监听 TCP。

## 刷入后验收

本板原厂 RCP 在握手时要求加密。该能力标志无法说明设备是否已绑定。CPCd 4.2.2 的安全状态查询发生在加密会话建立之后。固件不含任何设备的绑定密钥，也不会自动绑定、解绑或降级到明文。

正常启动需要本机匹配的 `/etc/cpcd/binding.key`。文件缺失或不可用时，`efr32` 记录原因并暂停启动。可先用 `logread -e efr32` 查看。恢复已有合法绑定文件后，目录权限应为 0700，文件应由 root 持有并设为 0600，再执行 `/etc/init.d/efr32 restart`。没有匹配文件时需由设备所有者确认原厂绑定及配对流程，不能据此认定芯片未绑定。

```sh
ubus call service list '{"name":"efr32"}'
logread | grep -Ei 'cpcd|cpc-hci|otbr|efr32|bluetooth|zigbeed'
bluetoothctl list
bluetoothctl show
ot-ctl rcp version
ot-ctl state
# 仅 v6 且启用 Zigbee 时，检查 zigbee 实例和串口
test -c /var/run/zigbeed/ttyZigbeeNCP && echo 'EZSP PTY ready'
```

首次启动没有配置 Thread 网络，`state` 返回 `disabled` 属正常。若要验证射频并发，在一个终端进入 `bluetoothctl` 并执行 `power on` 和 `scan le`，在另一个终端使用 `ot-ctl ifconfig up` 和 `ot-ctl scan`。确认两个扫描命令都完成，蓝牙仍能收到广播，日志中无 RCP 超时或服务重启。结束后执行 `scan off`，若原先 Thread 接口关闭则执行 `ot-ctl ifconfig down`。已连接 Thread 网络时可改用 `ot-ctl neighbor table` 并验证已有节点通信。

## 服务设置与备份

`/etc/config/efr32` 中的 `bluetooth`、`thread` 和 `zigbee` 分别控制三个客户端。缺省值均为 1，保留旧配置升级时同样适用。Thread 的 `auto_attach` 默认为 0，不自动建网或入网。已有 Thread 数据集时，可将它改成 1 以允许重启后恢复连接。

```sh
uci show efr32
# 关闭 Zigbee。重新启用时将 0 换成 1
uci set efr32.main.zigbee='0'
uci commit efr32
/etc/init.d/efr32 restart
```

Zigbeed 的 `host_token.nvm` 等文件保存在 `/etc/zigbeed/`，运行目录仅允许 root 访问。保留配置升级会备份这个目录、`/etc/otbr/` 和 CPC 绑定文件，备份可能包含网络凭据，请妥善保管。上层应用的设备数据库和配置需要单独管理。使用 `efr32-maint` 维护芯片前，工具会等待 Zigbeed 和其他无线进程全部退出。

## Zigbee2MQTT（实验性）

[Zigbee2MQTT](https://www.zigbee2mqtt.io/guide/installation/01_linux.html) 是连接 Zigbee 协调器和 MQTT 服务器的上层应用。基线镜像只提供 Zigbeed，未随它安装 Node.js、Zigbee2MQTT 或 MQTT 服务器。仅当应用运行在同一台路由器上、且有权限访问此串口时，才可在应用配置中尝试以下片段。另一台主机不能直接使用这个本地路径。

```yaml
serial:
  adapter: ember
  port: /var/run/zigbeed/ttyZigbeeNCP
```

[Zigbee2MQTT 的 EmberZNet 说明](https://www.zigbee2mqtt.io/guide/adapters/emberznet.html)明确将多协议固件列为不支持。这里的接法仅供实验。不要把多个客户端同时连到这个串口，也不要将应用指向 `/dev/ttyMSM2`。

实机试跑使用 Zigbee2MQTT 2.15.0 依赖的 `zigbee-herdsman` 11.4.3 Ember 驱动，经 SSH 转发串口字节，验证了首次连接、重连、进程恢复后重新连接、EZSP 18 协商、EUI64 和未入网状态。用该驱动自带的串口模块打开 Mac 端虚拟串口也通过了握手。独立 EZSP 探针完成 11 至 26 信道能量扫描。尚未验证在 OpenWrt 上运行完整应用、建网、设备配对、MQTT 消息收发或两个生产网络的并发运行。

## 编译

基线选择 `CONFIG_PACKAGE_zigbeed=y`。本地 `openthread-br` 配方覆盖固定 feed 的同名包。使用常规 `./scripts/feeds install -a`，不加 `-f`。准备好基线配置及工具链后，可单独运行 `make package/sbe1v1k/zigbeed/compile V=s`。

[软件包配方](../package/sbe1v1k/zigbeed/Makefile)面向 x86_64 Linux 构建机，需要 Java 21 和 unzip。OpenWrt 校验并解包 Simplicity SDK 2025.6.3、SLC 6.0.22 及配套 Python，生成工程后交叉编译，链接独立的 CPC v6 库及 SDK 内的 AArch64 musl 静态库。后者需要非 PIE 链接。仓库不存放 SDK 或预编译 Zigbeed，使用及分发时请查阅 SDK 自带的许可文件。
