# SBE1V1K 的 5 GHz STA Direct Switch

[917 补丁](../package/kernel/mac80211/patches/ath12k/917-wifi-ath12k-support-5GHz-STA-Direct-Switch.patch) 为 QCN9274 hw2.0 增加实验性三地址 STA 上联加速。默认关闭，原有 AP 加速继续由 `ppe_ds_band` 控制。STA 需要该掩码包含 5 GHz、硬件加解封装可用、非 MLO 且已完成授权。四地址 WDS、P2P、TDLS 和其他频段的上联不进入此路径。

实现参考 QSDK 的 [STA 索引映射](https://github.com/Telecominfraproject/wlan-ap/blob/4dda11dcf7455828e03a753079c520701f2f7a7c/feeds/qca-wifi-7/mac80211/patches-qca/ath12k/0337-09-QSDK-wifi-ath12k-Add-DS-support-for-station-mode.patch) 和 [发送地址查找](https://github.com/Telecominfraproject/wlan-ap/blob/4dda11dcf7455828e03a753079c520701f2f7a7c/feeds/qca-wifi-7/mac80211/patches-qca/ath12k/0335-UPSTREAM-DP-wifi-ath12k-Enable-AST-index-based-addre.patch)。PPE 保留下一跳的以太网地址，WLAN 通过独立的地址搜索表（AST）索引找到上游 AP。断开时先把队列交回 CPU，排空后清除索引。重连时重新读取无线对端的索引和缓存组。接口删除前可以保留虚拟端口（VP）的引用，所以单独看到 `vp:` 不能证明 STA 加速已生效。

## 开启与回退

在包含补丁的新固件上通过有线 LAN 管理路由器。以下命令使用本机当前的接口名，其他设备可用 `iw dev` 和 `ubus list 'wpa_supplicant.*'` 确认。重新关联会短暂中断上联网。参数在授权时读取，写入 sysfs 只影响本次启动。

```sh
param=/sys/module/ath12k_wifi7/parameters
cat "$param/ppe_ds_band" "$param/ppe_ds_sta"
echo 1 > "$param/ppe_ds_sta" &&
    ubus call wpa_supplicant.wl0.1-sta0 control '{"command":"REASSOCIATE"}'
```

如发生丢包、掉线或加速异常，执行以下命令回退。若无线芯片已进入故障保护，重启可恢复默认关闭状态。

```sh
echo 0 > /sys/module/ath12k_wifi7/parameters/ppe_ds_sta &&
    ubus call wpa_supplicant.wl0.1-sta0 control '{"command":"REASSOCIATE"}'
```

## 实机验收

1. 确认防火墙已开启软、硬件流量分载。先在关闭 STA 加速时记录基线，再开启测试。每轮新建连接，以免复用旧流表。使用有线 LAN 客户端向上游局域网的服务器发起双向流量，例如 `iperf3 -c <服务器地址> --bidir -t 30`。路由器自身发起的流量不适合验证转发。
2. 传输期间在仓库根目录运行 `ssh router 'sh -s -- wl0.1-sta0 10' < tests/sbe1v1k-sta-ds.sh`。脚本只读。返回 0 表示采样时仅有这个 DS 对端，发送确认和接收回收计数都有增长。返回 1 表示接口、绑定或计数器异常，返回 2 表示流量不足或同一无线芯片上有其他 DS 对端，无法单独归因。首次验收让同频 AP 客户端保持断开。
3. 对照 `/sys/kernel/debug/ath12k/*/direct_switch` 中的 `sta_uplink` 和 `port`，检查 `/sys/kernel/debug/ppe/flows` 中对应的 `ivp`、`vp` 及包计数。检查 `/sys/kernel/debug/ppe/direct_switch` 无故障，比较两轮吞吐、CPU 软中断与丢包。仅有 `running:1` 或一条启动日志不足以确认双向卸载。
4. 再测试同频 AP 并发、上游断线重连、切换 BSSID 和关闭开关后重新关联。检查 LAN 管理、DHCP、DNS、IPv4 NAT 和 IPv6 连通性。回退后应看不到该接口的 `sta_uplink` 记录，原有 AP 仍可转发。
