# SBE1V1K 板载 EFR32MG21 应用升级实验

**一台实机已从原厂升级到 2.7.3.0 并沿用加密绑定。集成版上传流程和回退尚未实机刷写验证。**
LuCI 只升级 OpenWrt。单独升级 OpenWrt 不会触发下面的传输，主机按现有配置选择 RCP 版本。原厂 v3 保留蓝牙和 Thread，v6 也可启动 [Zigbeed](EFR32.md)。

## 版本与板级核验

| 项目 | 原厂 | 候选 |
| --- | --- | --- |
| 主机 | CPCd 4.2.2，协议 3 | CPCd 4.7.1，协议 6，私有目录 /usr/lib/efr32-v6 |
| RCP | SL-OPENTHREAD 2.2.3.0 | [Simplicity SDK 2025.6.3](https://github.com/SiliconLabs/simplicity_sdk/releases/tag/v2025.6.3)，2.7.3.0，802.15.4 + BLE HCI，CPC Security |
| USART0 | TX PA5，RX PA6，CTS PA4，RTS PA0 | 相同，921600，硬件流控 |
| NVM3 | 初始化记录位于 0x42bec | 本地试编记录位于 0x43e98，具体位置随链接变化 |

原厂 RCP 应用从 0x4000 开始。反汇编 0xcc22、0xcc2c、0xcc42、0xcc5c 对应 USART 路由寄存器偏移 0x5c4、0x5bc、0x5b4、0x5b8。新版 uart_drv_hw_init 的四个写值与原厂一致。路由器的 BLSP3 UART 占用 TLMM 15–18。未用仪器验证电平。

两份应用的 NVM3 起点均为 0x74000，大小 40 KiB，缓存 200 项，最大对象 254 字节，预留 0。构建检查链接符号及初始化记录，维护工具限制写入区域在 [0x4000, 0x74000)。只接受单段应用，不含引导器、SE 或擦除命令。目标按 EFR32MG21A020F512IM32、38.4 MHz、CTUNE 140、RSSI 偏移 -11 dB 试编，实物型号、校准和引导器接受条件仍须确认。

主机复用 /etc/cpcd/binding.key，两个版本都开启加密。新版包含 ECDH 支持，工具不请求绑定、解绑或明文回退。**应用启动后仍可能写入持久存储**。布局一致无法证明 PSA ITS 和 NVM3 对象兼容。eMMC 备份不包含芯片内的实时绑定状态，恢复原厂应用也无法保证恢复绑定。

## 独立构建与只读检查

dev 上更改 scripts/efr32 或对应工作流会触发 SBE1V1K EFR32 application。工具与 SDK 的下载地址、摘要见 [ci.sh](../scripts/efr32/ci.sh)。产物包括未签名 GBL、SHA256SUMS 和节区报告。构建日期可能改变摘要。按 SDK 许可使用，原厂文件与密钥均不入库。只使用可信提交的构建，摘要只能检查完整性。

在电脑上可用以下命令复核从原厂 p27 或 p28 提取的 RCP 应用。须提供解包后的 GBL。

```sh
python3 scripts/efr32/board.py audit-stock "$STOCK"
```

在装有新版工具的路由器上，以下两项只校验文件。STOCK 和 APP 是文件路径，SHA256 是从可信构建独立核对的 64 位十六进制摘要。

```sh
efr32-maint check-stock "$STOCK"
efr32-maint check-v6 "$APP" "$SHA256"
```

## 仅限人工维护

先离线妥善保管原厂 RCP 应用、主机绑定文件和配置。确认供电稳定、有独立恢复途径、蓝牙和 Thread 均已启用。将文件放在本机，避免同时重启服务或升级系统。两种操作都会中断全部无线客户端，只有明确接受绑定丢失和设备无法启动风险后才可选用。

- 升级命令为 `efr32-maint upgrade "$APP" "$SHA256" "$STOCK" --confirm`，支持正常的 v3 或 v6 配置，拒绝 pending。当前镜像检查限定为本项目的 2.7.3.0 构建。
- 人工回退命令为 `efr32-maint recover "$STOCK" --confirm`，仅接受已核验的原厂应用。

参考 [Lite 的 GPIO 时序](https://github.com/roooccc/SBE1V1K-Lite/blob/90b7844db57b6683d20016dbc06b7d79f018b02f/package/silabs/sbe-bt/files/usr/sbin/sbe-bt-flash)，通过 GPIO v2 使用 TLMM42 RESET、64 BOOT。efr32-guard 在校验后直接发送内存中的同一份镜像。串口使用 115200、RTS/CTS 和换行符探测 Gecko 菜单。收到 CRC 请求后发送 128 字节块，逐块确认，拒绝取消、超时或错误菜单。确认菜单后释放 BOOT，收到 Serial upload complete 且回到菜单后才复位进入应用。此维护通道不提供 CPC 会话加密。

/etc/cpcd/rcp-profile 随保留配置升级保存。缺省或 v3 选择原厂，v6 仅为 CPCd 和已启用的无线客户端指定私有库。传输前写入 pending，传输失败或中断时禁止自动启动。先查日志和实际传输阶段，若确认尚未进入引导器且仍为原厂，可手动写回 v3 并启动 efr32。状态不明时不要猜测版本、清空 NVM3 或重新绑定。若重装系统丢失配置，须先恢复正确的配置和对应主机绑定。

传输成功仅初查 RCP 版本与 hci0。随后还须检查 CPC 加密握手、蓝牙和 Thread 同时扫描、各信道 RSSI、接口关闭后的 CPU 占用和断电重启。原厂 2.2.3.0 保留主机软件能量扫描。新版沿用 RCP 上报的能力，详见[原生扫描与 RSSI 核验](EFR32-RADIO.md)。
