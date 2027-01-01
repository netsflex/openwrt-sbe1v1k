# SBE1V1K 保留配置升级

适用于已将 eMMC 的 `user_data`（p42，ext3 或 ext4）按 UUID 启用为
`/overlay` 的 Askey SBE1V1K。固件不会自动开通、格式化或调整分区。
升级前备份配置和重要文件，确认 p42 有足够空间容纳一份新配置。
在 LuCI 上传本分支的 sysupgrade 镜像并保留配置。不要恢复完整旧 Overlay。

## 首次启动

1. OpenWrt 从 p29 恢复标准配置备份。预初始化脚本检查板型、新建的
   F2FS Overlay 状态、备份、分区名及启用的 UUID。fstools 初始化时
   可能清掉刚创建的 .fs_state，因此有升级归档且该标记缺失或为 1 时
   允许继续。已就绪的 2 和异常标记均跳过。匹配时临时禁用
   p29 上的 Extroot 项，保存刚恢复的配置。若包含 bin、sbin、lib
   或 usr 目录则停止自动迁移，避免带入旧的软件包。
2. S95done 完成后，S96sbe1v1k-extroot 再次核对目标，暂存新的
   upper 和空 work，把原来的两个目录移入 p42 的独立备份目录。
   若启用了 .extroot-default 校验，同时存档旧根文件系统 UUID，
   让 block 在下次挂载时记录新 UUID。成功卸载后才恢复 p29 的挂载配置，
   并自动再重启一次。
3. 等第二次启动完成再修改配置。普通启动、未保留配置的升级和未启用
   p42 的设备不会触发这次迁移。不要在迁移过程中断电。

## 验收

```sh
df -h /overlay /
grep ' /overlay ' /proc/mounts
dmesg | grep -i extroot
ls -ld /overlay/.extroot-backup.*
```

确认 /overlay 来自 /dev/mmcblk0p42，启动日志显示 switched to extroot。
原先自行安装的软件包需按新固件版本重新安装。仅在旧可写层中的文件
（包括未纳入升级备份的用户文件）请从 /overlay/.extroot-backup.*/upper
按需取回。不要整目录覆盖新系统。历史备份占用 p42 空间，可能含密钥，
不会自动清理。

如果仍在 p29，先检查 logread 和 dmesg 中的 extroot 消息、fstab、
分区 UUID 和剩余空间。不要直接启用未经确认的旧 upper。迁移失败时
可能留下 .extroot-stage.* 或 .extroot-backup.*，检查前请保留这些目录。
