SET NAMES utf8mb4;

-- 产品表拆出鉴权表（第 1 步：只动表，不改程序）
--
-- sys_auth_device：一条记录 = 某个 owner 在某个产品上的一种登录方式。
--   auth_mode        device_secret / product_secret / addr_only，三选一
--   auth_config      JSON。一型一密 {"pk":"...","ps":"..."}；一机一密、地址认证 {}（dk/ds、地址仍在设备表）
--   pk               由 auth_config.pk 自动生成，只读，全局唯一（没有 pk 的记录为 NULL，不受唯一约束）
--   protocol         协议标识
--   protocol_config  原产品扩展字段里的 protocolConfig（base64 的 JSON，格式不变）
--   auto_register    注册类型
--   同一产品同一 owner 只能有一条（uk_product_owner）
-- sys_device.auth_id：设备使用的登录方式。
--
-- 迁移：每个产品生成一条记录（owner = 产品 owner），设备的 auth_id 指向所属产品的那条。
-- 产品表新增 scope（private/public，默认 private）；pk/ps/auth_mode/protocol/auto_register/config 原样保留，新旧服务照常运行。
-- 可重复执行：已存在的表、列、记录不会重复创建。
-- 产品 pk 有重复时，插入整条失败、不写入任何记录（先处理重复 pk 再执行）：
--   SELECT pk, GROUP_CONCAT(id) FROM sys_product WHERE pk <> '' GROUP BY pk HAVING COUNT(*) > 1;
-- 不要加 update_time 列：通用接口自动生成的更新语句遇到 update_time 会出错（有智云已删掉这一列）。
-- 回滚：20261223_auth_device_rollback.sql

CREATE TABLE IF NOT EXISTS `sys_auth_device` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `product_id` int(11) NOT NULL COMMENT '产品ID',
  `owner` int(11) NOT NULL DEFAULT '1',
  `owner_dept` int(11) NOT NULL DEFAULT '0',
  `name` varchar(64) NOT NULL DEFAULT '' COMMENT '备注',
  `auth_mode` varchar(32) NOT NULL DEFAULT 'product_secret' COMMENT '认证方式 device_secret/product_secret/addr_only',
  `auth_config` json NOT NULL COMMENT '凭据：一型一密 {"pk","ps"}，其它 {}',
  `pk` varchar(60) GENERATED ALWAYS AS (NULLIF(JSON_UNQUOTE(JSON_EXTRACT(`auth_config`, '$.pk')), '')) STORED COMMENT '由 auth_config.pk 生成，只读',
  `protocol` char(50) NOT NULL DEFAULT '' COMMENT '协议标识',
  `protocol_config` text COMMENT '协议转换配置（base64 JSON）',
  `auto_register` char(1) DEFAULT NULL COMMENT '注册类型',
  `status` char(1) NOT NULL DEFAULT '0',
  `create_by` varchar(64) NOT NULL DEFAULT '',
  `create_time` datetime DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_pk` (`pk`),
  UNIQUE KEY `uk_product_owner` (`product_id`, `owner`),
  KEY `idx_product` (`product_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='设备鉴权（登录方式）';

SET @has_col = (SELECT COUNT(*) FROM information_schema.COLUMNS
                WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sys_device' AND COLUMN_NAME = 'auth_id');
SET @ddl = IF(@has_col = 0,
              "ALTER TABLE sys_device ADD COLUMN auth_id int(11) DEFAULT NULL COMMENT '登录方式 sys_auth_device.id' AFTER product, ADD KEY idx_auth_id (auth_id)",
              'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- 产品公共/私有：private 只有 owner 可见，public 所有人可见（程序在后续步骤里使用）
SET @has_col = (SELECT COUNT(*) FROM information_schema.COLUMNS
                WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sys_product' AND COLUMN_NAME = 'scope');
SET @ddl = IF(@has_col = 0,
              "ALTER TABLE sys_product ADD COLUMN scope varchar(16) NOT NULL DEFAULT 'private' COMMENT '可见范围 private/public' AFTER status",
              'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- 每个产品一条登录方式。protocolConfig 从产品 config（JSON 数组 [{name, value, ...}]）里按 name 取 value。
INSERT INTO sys_auth_device (product_id, owner, owner_dept, auth_mode, auth_config, protocol, protocol_config,
                             auto_register, status, create_by, create_time)
SELECT p.id, p.owner, p.owner_dept,
       IF(p.auth_mode IN ('device_secret', 'product_secret', 'addr_only'), p.auth_mode, 'product_secret'),
       IF(p.pk IS NOT NULL AND p.pk <> '', JSON_OBJECT('pk', p.pk, 'ps', IFNULL(p.ps, '')), JSON_OBJECT()),
       p.protocol,
       IF(JSON_VALID(p.config) AND JSON_SEARCH(p.config, 'one', 'protocolConfig', NULL, '$[*].name') IS NOT NULL,
          JSON_UNQUOTE(JSON_EXTRACT(p.config,
              REPLACE(JSON_UNQUOTE(JSON_SEARCH(p.config, 'one', 'protocolConfig', NULL, '$[*].name')), '.name', '.value'))),
          NULL),
       p.auto_register, '0', 'migration', NOW()
FROM sys_product p
WHERE NOT EXISTS (SELECT 1 FROM sys_auth_device a WHERE a.product_id = p.id AND a.owner = p.owner);

UPDATE sys_device d
JOIN sys_auth_device a ON a.product_id = d.product AND a.owner = (SELECT p.owner FROM sys_product p WHERE p.id = d.product)
SET d.auth_id = a.id
WHERE d.auth_id IS NULL;
