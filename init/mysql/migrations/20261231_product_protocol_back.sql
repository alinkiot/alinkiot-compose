SET NAMES utf8mb4;

-- 协议（protocol）和协议配置（protocol_config）放回产品表 sys_product。
-- 登录方式表 sys_auth_device 只保留认证方式、凭据、transport 等；它的 protocol / protocol_config 两列
-- 保留在库里但新版 alinkiot 不再读写，稳定后再另出脚本删除。
--
-- 做的事（可重复执行）：
--   1. 检查：同一产品下有多条登录记录、且非空的 protocol 或 protocol_config 不一致时，列出这些产品并报错停止，
--      不改任何数据。处理办法由人决定（例如把不一致的记录拆到新产品），处理后重新执行。
--      空值（空串 / NULL）不参与比较：产品下有的记录写了协议、有的没写，按写了的取。
--   2. sys_product 加 protocol varchar(50) NOT NULL DEFAULT ''、protocol_config mediumtext（列已存在则跳过）。
--   3. 从登录方式表回填。只填产品表里还是空的值，已有值不覆盖（上线后产品表是唯一来源，重复执行不会把
--      产品上改过的值冲回登录表的旧值）。
--   4. 核对条数：登录表里有非空协议（协议配置）的产品，产品表对应列必须非空，否则报错。
--      末尾输出汇总。
-- 没有 sys_auth_device 表（新装库、老库），或表里没有这两列：跳过 1、3、4，只加列。
--
-- 执行方式：mysql 客户端直接执行本文件，不要加 --force（出错要停在出错的语句上）。
-- 报错方式：检查或核对不通过时，故意执行一条查询不存在的表的语句，错误信息里带出产品 id 列表
--   （ERROR 1146 ... Table '库名.协议不一致的产品 id: ...' doesn't exist），同时先用 SELECT 列出明细。
--
-- 上线顺序：先在库里执行本脚本，再部署新版 alinkiot（新版读产品表的这两列；列还没加时新版会退回，
-- 但授权校验里联产品表的查询会报 1054，所以不要先上程序）。旧版程序不认识这两列，多出来的列不影响它。
-- 与 20261226_product_drop_auth_columns.sql 的关系：那个脚本原来会删掉 sys_product.protocol。
--   已经执行过的库，本脚本把列加回来并回填；还没执行过的库，先执行本脚本再执行那个脚本会丢掉协议列，
--   所以那个脚本已改成不再删 protocol（见该脚本）。
-- 执行前先备份 sys_product（建议 mysqldump 单表）。

-- 登录表和两列是否存在
SET @has_auth = (SELECT COUNT(*) FROM information_schema.TABLES
                 WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sys_auth_device');
SET @has_auth_proto = (SELECT COUNT(*) FROM information_schema.COLUMNS
                       WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sys_auth_device' AND COLUMN_NAME = 'protocol');
SET @has_auth_conf = (SELECT COUNT(*) FROM information_schema.COLUMNS
                      WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sys_auth_device' AND COLUMN_NAME = 'protocol_config');
SET @src = (@has_auth > 0 AND @has_auth_proto > 0 AND @has_auth_conf > 0);

-- 1. 检查：同一产品下非空值不一致（BINARY 比较，大小写不同也算不一致）
SET @conflict_sql = 'SELECT product_id,
       COUNT(*) AS auth_records,
       COUNT(DISTINCT BINARY NULLIF(TRIM(protocol), \'\')) AS protocols,
       COUNT(DISTINCT BINARY NULLIF(TRIM(protocol_config), \'\')) AS configs,
       GROUP_CONCAT(CONCAT(\'#\', id, \':\', IFNULL(NULLIF(TRIM(protocol), \'\'), \'(空)\')) ORDER BY id SEPARATOR \' \') AS records
FROM sys_auth_device
GROUP BY product_id
HAVING protocols > 1 OR configs > 1';

DROP TEMPORARY TABLE IF EXISTS tmp_protocol_conflict;
SET @ddl = IF(@src, CONCAT('CREATE TEMPORARY TABLE tmp_protocol_conflict AS ', @conflict_sql),
              'CREATE TEMPORARY TABLE tmp_protocol_conflict (product_id int)');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @n_conflict = IF(@src, (SELECT COUNT(*) FROM tmp_protocol_conflict), 0);

-- 有冲突：先列明细，再报错停止
SET @ddl = IF(@n_conflict > 0, 'SELECT * FROM tmp_protocol_conflict', 'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @ids = IF(@n_conflict > 0, (SELECT GROUP_CONCAT(product_id ORDER BY product_id SEPARATOR ',') FROM tmp_protocol_conflict), '');
SET @ddl = IF(@n_conflict > 0,
              CONCAT('SELECT 1 FROM `协议不一致的产品 id: ', @ids, '`'),
              'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

DROP TEMPORARY TABLE IF EXISTS tmp_protocol_conflict;

-- 2. 加列
SET @has_col = (SELECT COUNT(*) FROM information_schema.COLUMNS
                WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sys_product' AND COLUMN_NAME = 'protocol');
SET @ddl = IF(@has_col = 0,
              "ALTER TABLE sys_product ADD COLUMN `protocol` varchar(50) NOT NULL DEFAULT '' COMMENT '协议标识' AFTER `category`",
              'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @has_col = (SELECT COUNT(*) FROM information_schema.COLUMNS
                WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sys_product' AND COLUMN_NAME = 'protocol_config');
SET @ddl = IF(@has_col = 0,
              "ALTER TABLE sys_product ADD COLUMN `protocol_config` mediumtext COMMENT '协议配置（JSON：transform / modbus / gnss；老格式为 base64 转换定义）' AFTER `protocol`",
              'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- 3. 回填：只填产品表里还是空的值
SET @ddl = IF(@src,
  'UPDATE sys_product p
   JOIN (SELECT product_id,
                MIN(NULLIF(TRIM(protocol), \'\')) AS proto,
                MIN(NULLIF(TRIM(protocol_config), \'\')) AS conf
         FROM sys_auth_device
         GROUP BY product_id) a ON a.product_id = p.id
   SET p.protocol = IF(IFNULL(p.protocol, \'\') = \'\' AND a.proto IS NOT NULL, a.proto, p.protocol),
       p.protocol_config = IF(IFNULL(p.protocol_config, \'\') = \'\' AND a.conf IS NOT NULL, a.conf, p.protocol_config)',
  'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- 4. 核对条数
-- 登录表里有非空协议 / 协议配置的产品数，和其中产品表对应列非空的产品数
SET @ddl = IF(@src,
  'SELECT COUNT(DISTINCT IF(NULLIF(TRIM(a.protocol), \'\') IS NOT NULL, a.product_id, NULL)),
          COUNT(DISTINCT IF(NULLIF(TRIM(a.protocol), \'\') IS NOT NULL AND IFNULL(p.protocol, \'\') <> \'\', a.product_id, NULL)),
          COUNT(DISTINCT IF(NULLIF(TRIM(a.protocol_config), \'\') IS NOT NULL, a.product_id, NULL)),
          COUNT(DISTINCT IF(NULLIF(TRIM(a.protocol_config), \'\') IS NOT NULL AND IFNULL(p.protocol_config, \'\') <> \'\', a.product_id, NULL))
     INTO @auth_proto, @prod_proto, @auth_conf, @prod_conf
     FROM sys_auth_device a LEFT JOIN sys_product p ON p.id = a.product_id',
  'SELECT 0, 0, 0, 0 INTO @auth_proto, @prod_proto, @auth_conf, @prod_conf');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @bad = IF(@auth_proto <> @prod_proto OR @auth_conf <> @prod_conf, 1, 0);
SET @ddl = IF(@bad = 1,
              CONCAT('SELECT 1 FROM `回填条数核对失败: 协议 ', @auth_proto, ' -> ', @prod_proto,
                     ', 协议配置 ', @auth_conf, ' -> ', @prod_conf, '`'),
              'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- 汇总（产品总数、登录表有协议的产品数 -> 产品表有协议的产品数、登录表有协议配置的产品数 -> 产品表有协议配置的产品数）
SELECT (SELECT COUNT(*) FROM sys_product) AS products,
       (SELECT COUNT(*) FROM sys_product WHERE protocol <> '') AS products_with_protocol,
       (SELECT COUNT(*) FROM sys_product WHERE IFNULL(protocol_config, '') <> '') AS products_with_protocol_config,
       @auth_proto AS auth_products_with_protocol,
       @prod_proto AS migrated_protocol,
       @auth_conf AS auth_products_with_config,
       @prod_conf AS migrated_config,
       IF(@src, 'ok', 'skipped (no sys_auth_device.protocol / protocol_config)') AS backfill;
