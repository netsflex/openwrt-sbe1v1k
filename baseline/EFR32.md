# SBE1V1K 的 EFR32MG21

沿用[上游板级方案](https://github.com/openwrt/openwrt/pull/26362)。原厂多协议 RCP 在启动时由现有设备树释放复位。OpenWrt 镜像不包含 RCP 固件，正常启动和系统升级均不刷写 RCP、不自动绑定。独立构建、手动维护与风险见 [EFR32 升级说明](EFR32-UPGRADE.md)。CPCd 启动握手可能复位协处理器，重启 efr32 服务会同时中断两个协议。

- CPCd 4.2.2 独占 /dev/ttyMSM2，921600 波特，RTS/CTS。CPCd 使用 Mbed TLS 加密，套接字目录只允许 root 访问。
- 蓝牙桥通过 /dev/vhci 将 CPC 端点 14 注册为 BlueZ 可用的虚拟控制器。不要对物理 UART 运行 btattach。
- OTBR 使用 [Silicon Labs CPC 适配层](https://github.com/SiliconLabs/simplicity_sdk/tree/b41bec3ff2485199c1a5a9995b3e649e118c1b8d/protocol/openthread/platform-abstraction/posix) 和 spinel+cpc。端点 12 同时支持原厂单帧和带两字节大端长度前缀的单帧或多帧。网络接口为 wpan0，骨干接口默认 br-lan。IID 暂选 2，额外接收适配层的 IID 0 复位通知。需在实机核实 IID。
- 本地 openthread-br 配方覆盖固定 feed 的同名包。使用常规 feeds install -a，不加 -f。由 procd 统一管理三个进程。未开启 REST，不修改防火墙和 LAN 设置。

## 刷入后验收

本板原厂 RCP 在握手时要求加密。该能力标志无法说明设备是否已绑定。CPCd 4.2.2 的安全状态查询发生在加密会话建立之后。固件不含任何设备的绑定密钥，也不会自动绑定、解绑或降级到明文。

正常启动需要本机匹配的 /etc/cpcd/binding.key。文件缺失或为空时，efr32 记录原因并暂停三个进程。可先用 logread -e efr32 查看。恢复已有合法绑定文件后，目录权限应为 0700，文件应由 root 持有并设为 0600，再执行 /etc/init.d/efr32 restart。保留配置升级会备份该文件，请保护备份。没有匹配文件时需由设备所有者确认原厂绑定及配对流程，不能据此认定芯片未绑定。

具备匹配的绑定文件后，检查两个端点是否同时在线。

```sh
ubus call service list '{"name":"efr32"}'
logread | grep -Ei 'cpcd|cpc-hci|otbr|efr32|bluetooth'
bluetoothctl list
bluetoothctl show
ot-ctl rcp version
ot-ctl state
```

首次启动没有配置 Thread 网络，state 返回 disabled 属正常。若要验证射频并发，在一个终端进入 bluetoothctl 并执行 power on 和 scan le，在另一个终端使用 ot-ctl ifconfig up 和 ot-ctl scan。确认两个扫描命令都完成，蓝牙仍能收到广播，日志中无 RCP 超时或服务重启。结束后执行 scan off，若原先 Thread 接口关闭则执行 ot-ctl ifconfig down。已连接 Thread 网络时可改用 ot-ctl neighbor table 并验证已有节点通信。

## 服务设置

/etc/config/efr32 中 bluetooth 和 thread 分别控制两个客户端，默认都启用。auto_attach 默认为 0，不自动建网或入网。已有 Thread 数据集时，可将 auto_attach 改成 1 以允许重启后恢复连接。数据目录 /etc/otbr 可能包含网络凭据，请妥善保管配置备份。

```sh
uci show efr32
# 修改后应用
uci commit efr32
/etc/init.d/efr32 restart
```
