# 鉴权拆表（sys_auth_device）迁移记录与注意事项

2026-12-22 在有智云完成第 1、2 步。青云2、青云（共用 iot2 库）未动。

## 有智云做了什么

1. 预检：MySQL 5.7.40；126 个产品、784 台设备；重复 pk 一组（产品 96 与 108，同 pk 不同 ps）。
   按主人规则查在线：96 三套环境都无在线设备、7 天无活动；108 有 4 台在线 → 给 96 换新 pk（只在有智云换，旧值备份 /root/p96_bak.20261222.json）。
2. 第 1 步（只动表）：脚本 alinkiot-compose PR #5 `init/mysql/migrations/20261223_auth_device.sql` + `_rollback.sql`（PR 未合并，主人说脚本不动）。
   - 执行前整库备份：有智云 /root/iot_bak_before_auth_device_202612222205.sql
   - 结果：126 条登录方式（70 条带 pk）、4 条协议配置、784 台设备 auth_id 全部回填、scope 全 private，与产品表逐条比对 0 差异。
   - 之后重启后端让通用接口识别新表（DAO 在启动时按 show tables 生成）。
3. 联调发现并修复（有智云库上直接改，脚本已同步）：
   - 表里有 update_time 列时，通用接口自动生成的 PUT/POST 语句会崩（alinkdata_generate 的 update_time 分支产出嵌套列表）→ 删掉 update_time 列，`alinkdata_dao_cache:generate_tables_daos()` 重新生成语句，不用重启。删前备份 /root/auth_device_bak.20261222.json。
   - protocol NOT NULL 无默认值，新增不带协议报 1364 → 改为 DEFAULT ''。
4. 第 2 步（新服务读新表，缺表或缺记录退回产品表）：alinkiot PR #23，镜像 main-0.0.45 = 6bca398，22:48:46 部署有智云。
   - PR #24（凭据非法时返回“凭据格式不正确”）已合并到 main，但没进 main-0.0.45，下个版本带上。
   - 部署后：登录 0 失败，数据正常入库，连接和影子数逐步回升。

## 下次（iot2：青云2 + 青云）要注意

- iot2 被新版（青云2）和旧版（青云）同时使用。动表前确认旧服务能容忍新增列（sys_device.auth_id、sys_product.scope）；旧服务的鉴权代码也要改成读新表，新旧服务要一起改好一起上，否则旧服务读产品表、新服务读新表，两边配置会分叉。
- 新服务在登录方式变更时会同步回写产品表（owner 自己的记录），在旧服务改完之前这是两边一致的保证，不能去掉。
- 先在 iot2 处理产品 96 的重复 pk（同样先查在线设备，备份后再换），否则唯一索引建不上、插入整条失败（不会写入半截数据）。
- 迁移脚本用 PR #5 的最新版（已去掉 update_time、protocol 有默认值）。
- 执行前整库备份；执行后要重启后端（青云2 新版）才能用通用接口 auth_device。
- 重启会清掉运行时设置：有智云的影子应答缓存 1 小时（`application:set_env(alinkiot_devlink, server_shadow_tcp_ttl, 3600)`）每次重启后要重新设，或者先把它做成配置项。
- 重启后设备和影子自动重连，回到原来数量要几分钟到十几分钟；崩溃日志里只有 Redis 连接超时是原有问题。
- 打包交给 Surface运维bot 时，一个版本只发一次交接；改了提交要等对方回复后再发更正，避免标签被反复改（这次 main-0.0.45 被改了两次、重启了三次）。
- 改了标签后 GitHub Release 会变成草稿（untagged），要 `gh release edit <id> --tag <tag> --draft=false` 修回。

## 主人的决定

- 新旧服务、三套环境都要上，先有智云，再 iot2。
- 三种认证方式都建一条记录；凭据放 auth_config JSON（一型一密 {pk,ps}，其它 {}）；pk 由 JSON 生成并唯一；(product_id, owner) 唯一。
- 公共产品可被别人使用，登录方式各人建各人的，动态创建的设备归登录方式的 owner。
- 新建产品不自动生成登录方式，用户自己加。
