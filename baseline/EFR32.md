# SBE1V1K 的 EFR32MG21

沿用[上游板级方案](https://github.com/openwrt/openwrt/pull/26362)。原厂多协议 RCP 在启动时由现有设备树释放复位。此集成不含无线芯片镜像，不执行刷写、配对绑定或 GPIO 操作。CPCd 启动握手可能复位协处理器，重启 efr32 服务会同时中断两个协议。

- CPCd 4.2.2 独占 /dev/ttyMSM2，921600 波特，RTS/CTS。板内 UART 按未加密 CPC 配置，套接字目录只允许 root 访问。如果握手报告加密或协议不兼容，请保留日志，勿重新绑定或更新无线固件。
- 蓝牙桥将 Bluetooth RCP 端点接到内核 H4 和 BlueZ。不要对物理 UART 运行 btattach。
- OTBR 使用 [Silicon Labs CPC 适配层](https://github.com/SiliconLabs/simplicity_sdk/tree/b41bec3ff2485199c1a5a9995b3e649e118c1b8d/protocol/openthread/platform-abstraction/posix) 和 spinel+cpc。网络接口为 wpan0，骨干接口默认 br-lan。IID 暂选 2，额外接收适配层的 IID 0 复位通知。需在实机核实 IID。
- 本地 openthread-br 配方覆盖固定 feed 的同名包。使用常规 feeds install -a，不加 -f。由 procd 统一管理三个进程。未开启 REST，不修改防火墙和 LAN 设置。

## 刷入后验收

先检查两个端点是否同时在线。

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
