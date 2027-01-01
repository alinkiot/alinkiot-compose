# AlinkIoT 一键部署

基于 Docker Compose 的 AlinkIoT 物联网平台一键部署方案，整合了后端服务、前端界面、关系型数据库与时序数据库。

## 分支说明

| 分支 | 说明 |
|------|------|
| `main` | 全新架构的版本 |
| `dev` | 旧版本 |

> 请根据需要切换到对应分支后再进行部署，例如使用全新架构版本：
>
> ```bash
> git checkout main
> ```

> ⚠️ 不同分支使用的 `alinkiot` 后端镜像版本不同，且会随版本迭代更新。实际版本**以所在分支的 `docker-compose.yaml` 为准**，可执行以下命令查看：
>
> ```bash
> grep "alinkiot:" docker-compose.yaml
> ```
>
> 当前各分支参考版本（可能已更新）：
>
> | 分支 | alinkiot 镜像 |
> |------|---------------|
> | `main` | `registry.cn-hangzhou.aliyuncs.com/uzyiot/alinkiot:main-0.0.42` |
> | `dev` | `registry.cn-hangzhou.aliyuncs.com/uzyiot/alinkiot:dev-0.0.391` |

## 架构组成

`docker-compose.yaml` 中定义了以下服务，运行在同一个 `alink-network` 桥接网络内：

| 服务 | 镜像 | 说明 | 对外端口 |
|------|------|------|----------|
| `alinkiot-mysql` | `mysql:8.0` | 业务数据库，存储平台配置、设备、用户等数据 | `3306` |
| `alinkiot-tdengine` | `tdengine/tdengine:3.0.3.2` | 时序数据库，存储设备上报的时序数据 | `6030`、`6041`、`6043-6049`(TCP/UDP) |
| `alinkiot` | `registry.cn-hangzhou.aliyuncs.com/uzyiot/alinkiot:<分支对应版本>` | 平台核心后端服务（镜像 tag 以所在分支的 `docker-compose.yaml` 为准，详见上文「分支说明」） | `18888`(API)、`1883`(MQTT)、`8083`(MQTT over WS)、`6500` |
| `nginx` | `nginx:alpine` | 托管 `www/dist` 中的前端静态资源并反向代理 | `58080` |

仓库自带前端压缩包 `www/dist.zip`（基线版本）。运行方式分两种：

- `install`（不带参数）：**纯离线**——每次都从 `www/dist.zip` 解压覆盖 `www/dist`，全程不联网。
- `install update`：**联网更新**——调用 GitHub API 取 [alinkiot_dashboard](https://github.com/alinkiot/alinkiot_dashboard) 最新 release tag，拼出 `releases/download/<tag>/dist.zip` 下载并覆盖 `www/dist`，无需手动改版本号；失败则报错退出。

解压完成后启动 Docker Compose 服务。Nginx 将 `www/dist` 挂载到容器内的 `/var/www/html`，并将 `/iotapi` 反向代理到后端 `18888`、`/mqtt` 反向代理到后端 `8083`。

> 💡 `install` 全程离线、稳定可复现（`FRONTEND_URL` 对它无效）；只有 `install update` 才走网络并自动探测最新版本。update 时 API 不可达会回退到内置默认 tag `v0.0.13`。

## 目录结构

```
alinkiot-compose/
├── docker-compose.yaml      # 编排文件
├── install.sh               # install=离线解压dist.zip；update=自动取最新tag下载前端
├── install.cmd              # Windows，同 install.sh
├── config/
│   ├── etc/                 # AlinkIoT 后端配置（emqx.conf、证书、插件等）
│   ├── nginx.conf           # Nginx 站点配置
├── init/
│   ├── mysql/backup.sql.gz  # MySQL 初始化脚本（gzip，首次启动自动导入；只含表结构和基础数据，默认账号 admin / admin123）
│   └── tdengine/init.sql    # TDengine 初始化脚本
├── www/
│   ├── dist.zip             # 仓库自带的前端压缩包（install 从中解压）
│   ├── dist/                # 解压后的前端静态文件（gitignore，不入库）
│   └── upload/              # 上传文件目录
└── log/                     # 各服务日志挂载目录（mysql / tdengine / nginx / alinkiot）
```

## 前提条件

- 已安装 **Docker**
- 已安装 **Docker Compose**
- Linux/macOS 使用 `install.sh` 首次部署需安装 `unzip`（仅 `update` 更新前端时额外需要 `curl`）
- Windows 使用 `install.cmd`，需安装 Docker Desktop（含 Docker Compose）和 Windows PowerShell

查看 Docker / Compose 版本：

```bash
docker -v
docker compose version
```

## 一键安装

在项目根目录执行：

```bash
./install.sh
```

Windows 在项目目录双击 `install.cmd`，或在命令提示符中运行：

```bat
install.cmd
```

该命令会从仓库自带的 `www/dist.zip` 离线解压出前端并启动服务，**不联网**。若要把前端更新到最新版，改用 `install update`（见[更新前端版本](#更新前端版本)）。

首次启动时：

- MySQL 会自动执行 `init/mysql/` 下的 SQL 完成数据库初始化（`backup.sql.gz`，表结构和菜单、字典、角色等基础数据；默认管理员 admin / admin123，首次登录后请修改）。
- TDengine 会自动执行 `init/tdengine/init.sql` 创建数据库并设置 root 密码。

启动完成后访问：

| 服务 | 地址 | 说明 |
|------|------|------|
| 平台前端 | `http://<服务器IP>:58080/` | Nginx 托管的 Web 控制台 |
| 后端 API（直连） | `http://<服务器IP>:18888/iotapi` | 后端 REST API 直接访问 |
| 后端 API（代理） | `http://<服务器IP>:58080/iotapi` | 经 Nginx 反向代理的 API 入口 |
| MQTT | `mqtt://<服务器IP>:1883` | 设备 MQTT 接入端口 |
| MQTT over WebSocket | `ws://<服务器IP>:8083/mqtt` | 设备 MQTT over WS 接入端口（经 Nginx 代理） |
| MQTT over WebSocket（直连） | `ws://<服务器IP>:8083` | 后端 MQTT over WS 直接访问 |

查看运行状态与日志：

```bash
docker-compose ps
docker-compose logs -f alinkiot
```

## 不带 nginx 的部署方式（后端直接托管前端）

alinkiot 后端可以直接托管前端 `dist`，不再需要 nginx 容器。使用 `docker-compose.standalone.yaml`：

```bash
# 前端先放到 www/dist（./install.sh 会解压；也可自行放入构建产物），然后：
COMPOSE_FILE=docker-compose.standalone.yaml ./install.sh
# 或者只起服务：
docker compose -f docker-compose.standalone.yaml up -d
```

与 nginx 方式的区别：

| 项 | nginx 方式（`docker-compose.yaml`，保留不变） | 不带 nginx（`docker-compose.standalone.yaml`） |
|----|------|------|
| 前端入口 | 宿主机 `58080` -> nginx:80 | 宿主机 `58080` -> alinkiot:`18888` |
| API | `58080/iotapi`（nginx 代理）或 `18888/iotapi` | 同一个端口 `58080/iotapi`，`18888` 仍可直连 |
| 前端文件 | `./www/dist` 挂进 nginx | `./www/dist` 只读挂进 alinkiot 容器 `/opt/alinkiot/www/dist` |
| 刷新子路径（history 路由） | nginx `try_files` 回退 index.html | 后端 `dashboard.spa_fallback` 回退 index.html |
| HTTPS | 外部终结（负载均衡、宿主机网关等） | 同左，本仓库不处理 |

注意：

- 两个 compose 文件不要同时启动（容器名、端口会冲突）。
- 需要镜像里包含后端托管前端的功能（alinkiot 仓库 PR #61 及默认开启的后续 PR）；`docker-compose.standalone.yaml` 里的镜像 tag 只是占位，换成包含该功能的实际 tag 后再部署；旧镜像没有这个功能，`58080` 上打不开前端。
- 后端托管前端默认开启，不需要配置：`web_root` 默认 `/opt/alinkiot/www/dist`（即上面的挂载路径），`spa_fallback` 默认 `true`。目录不存在或没有 `index.html` 时自动不生效，所以 nginx 方式（不把 dist 挂进 alinkiot 容器）行为不变，两种方式共用同一份 `config/etc/alinkiot.config`。要显式关闭，在 `alinkiot_dashboard` 段加 `{web_root, ""}`。
- 后端对 `/iotapi`、`/mqtt`（含 `/iotapi/debug`）前缀永不回退成 `index.html`；`index.html` 不缓存，`static/` 下带 hash 的文件长缓存，有同名 `.gz` 且浏览器接受 gzip 时直接返回 `.gz`。
- 前端同名目录 `swagger-ui` 以 `dist/swagger-ui` 为准（与 nginx 方式一致）；镜像内 `www/swagger-ui` 只在 dist 里没有对应文件时才生效。

### `/debug` 与 `/iotapi/debug` 的路径

erl_cli 远程调试通道（WebSocket）在后端的路径是 `<basePath>/debug`，即 **`/iotapi/debug`**（`alinkiot_dashboard_mqtt:route/2` 用 `swagger-base.json` 里的 `basePath` 拼出）。以后端为准。

`config/nginx.conf` 里的 `location ^~ /debug` 把 `/debug` 代理到后端 `http://alinkiot:18888/debug`，后端没有这个路径，请求会 404。`/iotapi/debug` 已被 `location ^~ /iotapi` 覆盖，其中带了 `Upgrade` 头，但没有 `Connection "upgrade"` 和长读超时，长连接的调试会话可能被 nginx 默认 60 秒读超时断开。如果要经 nginx 使用调试通道，建议把 `/debug` 这一段改成 `location ^~ /iotapi/debug`，`proxy_pass http://alinkiot:18888/iotapi/debug;`，保留现有的 WebSocket 升级和 `proxy_read_timeout 3600s`。本仓库的 `config/nginx.conf` 没有改动；线上 nginx 配置是否一致请运维自行核对，本次不改线上。不带 nginx 方式直接访问 `58080/iotapi/debug`，没有这个问题。

## 启动 / 重启 / 停止

```bash
# 重新拉起（先停后起，常用于更新配置或镜像后）
docker-compose down && docker-compose up -d

# 停止并删除所有容器
docker-compose down

# 停止并删除所有容器和数据卷（⚠️ 会清空 mysql_data、tdengine_data 等卷中的数据，不可逆）
docker-compose down -v
```

> ⚠️ `docker-compose down -v` 会删除数据卷，导致数据库数据全部丢失，仅在确认需要彻底清库时使用。

## 数据库运维

### TDengine

默认账号 `root`，初始化脚本设置的密码为 `a112345666`。

#### 手动初始化（如需重新执行）

```sql
CREATE DATABASE IF NOT EXISTS alinkiot;
ALTER USER root PASS 'a112345666';
```

进入容器执行：

```bash
docker exec -it alinkiot-tdengine taos
# 在 taos 命令行中粘贴上面的 SQL
```

#### 备份

```bash
taosdump -h localhost -P 6030 -D alinkiot -o /file/path
```

- `-D alinkiot`：指定要备份的数据库
- `-o /file/path`：备份输出目录

#### 导入

```bash
taosdump -i /file/path -h localhost -P 6030
```

- `-i /file/path`：指定备份数据所在目录

> `taosdump` 可在安装了 TDengine 客户端的宿主机执行，或进入 `alinkiot-tdengine` 容器内执行：`docker exec -it alinkiot-tdengine bash`。

### MySQL

`docker-compose.yaml` 中默认配置：

- root 密码：`alinkiot`
- 业务库：`alinkiot`
- 业务账号：`alinkiot` / 密码 `a112345666`

#### 备份

```bash
mysqldump -u root -p alinkiot > backup.sql
```

执行后按提示输入 root 密码，`alinkiot` 为库名，导出到当前目录 `backup.sql`。

进入容器执行（宿主机未装 mysql 客户端时）：

```bash
docker exec alinkiot-mysql sh -c 'mysqldump -u root -p"alinkiot" alinkiot' > backup.sql
```

#### 恢复 / 导入

将 SQL 文件放入 `init/mysql/` 目录可在**首次启动**时自动导入；对已运行实例手动导入：

```bash
docker exec -i alinkiot-mysql sh -c 'mysql -u root -p"alinkiot" alinkiot' < backup.sql
```

## 更新前端版本

默认运行 `install.sh` / `install.cmd`（不带参数）每次都从仓库自带的 `www/dist.zip` 解压覆盖 `www/dist`，**全程不联网**。需要更新到最新前端时，加 `update` 参数（联网，失败即报错）：

```bash
./install.sh update
```

Windows 命令提示符：

```bat
install.cmd update
```

`update` 会自动请求 GitHub API `https://api.github.com/repos/alinkiot/alinkiot_dashboard/releases/latest`，取返回 JSON 里的 `tag_name`（如 `v0.0.3`），拼出 `https://github.com/alinkiot/alinkiot_dashboard/releases/download/<tag>/dist.zip` 下载。若 API 不可达（断网、限流等），则回退到脚本内置的 `DEFAULT_TAG`（默认 `v0.0.13`）。

如需固定到某个版本或走自定义镜像，可用 `FRONTEND_URL` 环境变量覆盖自动探测（仅 `update` 生效；设置后脚本直接使用该地址，不再请求 API）：

```bash
FRONTEND_URL=https://github.com/alinkiot/alinkiot_dashboard/releases/download/v0.0.13/dist.zip ./install.sh update
```

## 常见操作速查

| 操作 | 命令 |
|------|------|
| 一键安装并启动（Linux/macOS，离线用自带前端） | `./install.sh` |
| 一键安装并启动（Windows，离线用自带前端） | `install.cmd` |
| 重启全部服务 | `docker-compose down && docker-compose up -d` |
| 查看状态 | `docker-compose ps` |
| 查看后端日志 | `docker-compose logs -f alinkiot` |
| 更新前端版本（Linux/macOS） | `./install.sh update` |
| 更新前端版本（Windows） | `install.cmd update` |
| 停止并移除容器 | `docker-compose down` |
| 停止并清空数据卷 | `docker-compose down -v`（危险） |
| 进入 TDengine CLI | `docker exec -it alinkiot-tdengine taos` |
| 进入 MySQL CLI | `docker exec -it alinkiot-mysql mysql -uroot -palinkiot` |

## 技术支持

部署或使用过程中遇到问题，欢迎通过以下方式联系获取支持：

| 助手微信 | 公众号 |
|:---:|:---:|
| <img src="docs/images/assistant-qrcode.png" width="180" alt="助手微信二维码" /> | <img src="docs/images/official-account-qrcode.jpg" width="180" alt="公众号二维码" /> |
| 扫码添加助手微信 | 扫码关注公众号 |
