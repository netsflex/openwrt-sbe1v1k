# SBE1V1K 的 STA Direct Switch

[917 补丁](../package/kernel/mac80211/patches/ath12k/917-wifi-ath12k-support-STA-Direct-Switch.patch) 默认开启普通三地址 STA 上联加速，覆盖 2.4、5 和 6 GHz。驱动在连接授权时读取实际信道，沿用 AP 的 `ppe_ds_band` 设置。选用哪张无线网卡、哪个接口和哪个 PPE 节点均由运行时状态决定。

- `ppe_ds_band` 默认是 `2,5,6`，也接受 `all`、`0` 或上述频段的子集。修改它会同时影响 AP 和 STA 后续的授权。
- `ppe_ds_sta` 默认是 `Y`，设为 `0` 可以单独关闭所有普通 STA 的 Direct Switch，保留 AP 加速。
- 只有已注册 Direct Switch、硬件加密和收发封装卸载可用、且关联 AP 的地址索引有效时，驱动才会启用此路径。MLO、四地址 WDS、P2P 和 TDLS 对端保留原有回退路径。

实现参考 QSDK 的 [STA 索引映射](https://github.com/Telecominfraproject/wlan-ap/blob/4dda11dcf7455828e03a753079c520701f2f7a7c/feeds/qca-wifi-7/mac80211/patches-qca/ath12k/0337-09-QSDK-wifi-ath12k-Add-DS-support-for-station-mode.patch) 和 [发送地址查找](https://github.com/Telecominfraproject/wlan-ap/blob/4dda11dcf7455828e03a753079c520701f2f7a7c/feeds/qca-wifi-7/mac80211/patches-qca/ath12k/0335-UPSTREAM-DP-wifi-ath12k-Enable-AST-index-based-addre.patch)。PPE 保留下一跳的以太网地址，WLAN 通过独立的地址搜索表（AST）索引找到上游 AP。断开时先把队列交回 CPU，排空后清除索引。重连时重新读取无线对端的索引和缓存组。接口删除前可以保留虚拟端口（VP）的引用，所以单独看到 `vp:` 不能证明 STA 加速已生效。

## 查看设置和临时回退

在包含补丁的新固件上运行以下只读命令，确认参数和 STA 接口。正常使用无需手动开启。

```sh
param=/sys/module/ath12k_wifi7/parameters
cat "$param/ppe_ds_band" "$param/ppe_ds_sta"
iw dev
ubus list 'wpa_supplicant.*'
```

如需对照测试或排查丢包，通过有线 LAN 管理路由器。下面的函数在只有一个 managed 接口时自动选择它。存在多个 STA 时，把 `iw dev` 列出的目标接口名作为第二个参数传入。参数对所有 STA 生效，已连接的接口要等到下一次授权才会应用。重新关联会短暂中断该上联。

```sh
set_sta_ds() {
    local sta="${2:-}"
    case "${1:-}" in
        0|1) ;;
        *) return 1 ;;
    esac
    if [ -z "$sta" ]; then
        sta=$(iw dev | awk '
            $1 == "Interface" { name=$2 }
            $1 == "type" && $2 == "managed" { selected=name; n++ }
            END { if (n != 1) exit 1; print selected }
        ') || { echo "请指定一个 STA 接口"; return 1; }
    fi
    ubus list 'wpa_supplicant.*' | grep -Fxq "wpa_supplicant.$sta" || return 1
    echo "$1" > /sys/module/ath12k_wifi7/parameters/ppe_ds_sta &&
        ubus call "wpa_supplicant.$sta" control '{"command":"REASSOCIATE"}'
}
```

调用 `set_sta_ds 0` 临时关闭，调用 `set_sta_ds 1` 恢复。sysfs 写入仅在本次启动有效，重启后按模块加载参数执行，未配置时默认开启。

## 实机验收

1. 在支持的各个频段分别建立普通 STA 上联。确认防火墙已开启软、硬件流量分载。先在关闭 STA 加速时记录基线，再开启测试。每轮新建连接，以免复用旧流表。使用有线 LAN 客户端向上游局域网的服务器发起双向流量，例如 `iperf3 -c <服务器地址> --bidir -t 30`。路由器自身发起的流量不适合验证转发。
2. 开启加速后，在传输期间从仓库根目录运行 `ssh router 'sh -s' < tests/sbe1v1k-sta-ds.sh`。脚本只读，默认采样 10 秒，自动查找唯一的 `sta_uplink`。如有多个绑定，使用 `ssh router 'sh -s -- <STA接口名> 10' < tests/sbe1v1k-sta-ds.sh`，运行前替换尖括号及其中的文字。
3. 返回 0 表示采样时仅有这个 DS 对端，发送确认和接收回收计数都有增长。返回 1 表示接口、绑定或计数器异常，返回 2 表示流量不足或同一无线芯片上有其他 DS 对端，无法单独归因。首次验收让同频 AP 客户端保持断开。
4. 对照 `/sys/kernel/debug/ath12k/*/direct_switch` 中的 `sta_uplink` 和 `port`，检查 `/sys/kernel/debug/ppe/flows` 中对应的 `ivp`、`vp` 及包计数。检查 `/sys/kernel/debug/ppe/direct_switch` 无故障，比较两轮吞吐、CPU 软中断与丢包。仅有 `running:1` 或一条启动日志不足以确认双向卸载。
5. 再测试同频 AP 并发、上游断线重连、切换 BSSID 和关闭开关后重新关联。检查 LAN 管理、DHCP、DNS、IPv4 NAT 和 IPv6 连通性。回退后应看不到该接口的 `sta_uplink` 记录，原有 AP 仍可转发。MLO 和四地址 WDS 上联也应保持连通且无 `sta_uplink` 记录。
