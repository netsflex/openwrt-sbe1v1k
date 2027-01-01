# EFR32MG21 原生能量扫描与 RSSI 核验

实机为 SBE1V1K，OpenWrt 8f998b2d47，RCP 为 Actions 产物 18410008795，SL-OPENTHREAD 2.7.3.0，CPC 4.7.1 协议 v6。端点 12 和 14 均启用加密。本次没有刷写或改变持久校准值。

## 扫描路径

OpenThread 补丁只对原厂版本前缀 SL-OPENTHREAD/2.2.3.0_ 屏蔽 OT_RADIO_CAPS_ENERGY_SCAN，以规避原厂可能不报告完成事件的问题。其他版本原样返回能力位。新主机包安装后可用 `ot-ctl scan energy 300` 复查。

实机当时运行的旧主机包会强制软件扫描。测试期间 Thread 未组网，临时停止 OTBR，直接用加密 CPC 端点 12、IID 2，按 [RadioSpinel::EnergyScan](https://github.com/openthread/openthread/blob/d1f8c0a6badbfbd3ed60b5ed62e82826c6ba1a84/src/lib/spinel/radio_spinel.cpp) 的顺序设置 MAC_SCAN_MASK、MAC_SCAN_PERIOD、MAC_SCAN_STATE。每个信道等待 MAC_ENERGY_SCAN_RESULT 和 IDLE 两个通知。未与运行中的 OTBR 争用端点。测试后恢复 OTBR，CPCd 和蓝牙桥 PID 未变。下表是芯片原生路径的结果，后续在 OpenWrt 8285c23b 上通过 ot-ctl 验证了原生路径，见下文。

## 300 ms 每信道，11 至 26 顺序

每轮 16 个信道均收到结果及 IDLE。蓝牙扫描开启期间，BlueZ 的 RSSI 事件计数从 4 增至 29，再到 38。Discovering 表明扫描会话正在进行，不代表蓝牙连续占用射频。

| BLE 扫描 | -128 次数 | 原始返回值 |
|---|---:|---|
| 关闭，第一轮 | 0 | 1 -7 -2 2 -27 -29 -31 -33 -44 -46 -49 -51 -50 -49 -54 -41 |
| 开启，第一轮 | 8 | -93 -128 -128 -128 -89 -87 -92 -87 -128 -78 -128 -128 -128 -85 -128 -90 |
| 开启，第二轮 | 0 | -92 -93 -56 -76 -62 -23 -29 -33 -39 -47 -49 -49 -50 -52 -51 -41 |
| 关闭，第二轮 | 0 | 1 -7 -1 2 -27 -28 -31 -33 -42 -47 -49 -52 -52 -53 -53 -41 |

## 调度与校准

- [SDK radio.c](https://github.com/SiliconLabs/simplicity_sdk/blob/b41bec3ff2485199c1a5a9995b3e649e118c1b8d/protocol/openthread/platform-abstraction/efr32/radio.c) 的 efr32StartEnergyScan 通过 radioSetRx 启动后台接收。efr32ScanTimerHandler 每 8 个符号取样，跳过无效 RAIL 读数，返回窗口最大值。初值 ENERGY_READS_MAX 为 -128。没有有效样本时也可以正常收到结束事件，应将 -128 标为可疑缺样，不能直接当成低噪声。
- 生成配置 sl_802154_radio_priority_config.h 的后台接收优先级为 255。sl_btctrl_scheduler_priority_config.h 中 BLE 扫描内部范围为 191 至 143，经 RAIL 窗口 16 至 32 映射，数值越小优先级越高。与蓝牙抢占接收窗口的推测相符。尚无芯片内调度轨迹，不能据此认定每个缺样的原因。此次不调整全局优先级，以免影响连接事件。
- Actions 镜像中 0x9902 至 0x990a 向 RAIL_SetRssiOffset 传入 -11，与构建配置和 Lite 试编参考一致。单一偏移无法解释并发时才出现的 -128。HFXO 配置 38.4 MHz、CTUNE 140，允许使用制造校准值，实际生效的晶振校准值未测。
- 同机 Wi-Fi AP 在信道 1，中心 2412 MHz，带宽 20 MHz，报告发射功率 30 dBm。Thread 11 至 14 的中心频率为 2405 至 2420 MHz，与其重叠。强峰值可能来自同机发射或近场耦合。没有关闭用户的 AP，也没有已知功率的参考源，尚不能确认绝对误差。后续可在维护窗口固定 BLE 条件，对比 AP 静默和发射时的信道分布，再用校准信号源核对多点误差。

## SBE1V1K 的 BlueZ 主动发现默认值

在 OpenWrt 8285c23b 上，`ot-ctl scan energy 300` 的 Spinel 日志确认了 MAC_SCAN_STATE 和 MAC_ENERGY_SCAN_RESULT。固定 BLE 发现间隔 11.25 ms，每信道扫描 300 ms，交错测试六档窗口。下表按每轮首次收到不同 BLE 广播地址的时间统计，地址数量不等同于物理设备数量。

| 扫描窗口 | 名义占空比 | 返回 -128 的次数 / 信道读数 | 发现第 10 个地址的中位耗时 |
| --- | --- | --- | --- |
| 3.750 ms | 33.3% | 0 / 96 | 449 ms |
| 4.375 ms | 38.9% | 0 / 96 | 328 ms |
| 5.000 ms | 44.4% | 9 / 64 | 346 ms |
| 11.250 ms | 100% | 24 / 64 | 326 ms |

因此选用 7/18 作为本板的默认窗口占比。该结果限于本次测试环境。仅调整主动发现，保持连接、自动连接和被动监测参数不变。

首次启动或保留配置升级后，板级脚本在 bluetoothd 启动前向 `/etc/bluetooth/main.conf` 的 `[LE]` 段添加以下设置，单位为 0.625 ms。若任一项已有显式设置，脚本保留原配置，不补写另一项。

```ini
[LE]
ScanIntervalDiscovery=18
ScanWindowDiscovery=7
```

可用 `btmgmt -i 0 read-sysconfig` 复查内核参数。默认情况下类型 0x0011 应显示 1200，0x0012 应显示 0700，均按小端字节序。需要恢复全窗口扫描时可显式设置两项为 18。
