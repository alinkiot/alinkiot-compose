SET NAMES utf8mb4;

-- 产品认证方式三选一（新版 alinkiot，main-0.0.40 起）：
--   device_secret  一机一密：设备 dk/ds（MQTT uzy_1_、TCP reg,1）
--   product_secret 一型一密：产品 pk/ps（MQTT uzy_2_、TCP reg,2），默认
--   addr_only      地址认证：只凭已建档的设备地址（协议里没有密钥字段的设备，如 GH2616）
-- 必须在新版程序上线前执行：程序查询产品时会读取 auth_mode 列。
SET @has_col = (SELECT COUNT(*) FROM information_schema.COLUMNS
                WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sys_product' AND COLUMN_NAME = 'auth_mode');
SET @ddl = IF(@has_col = 0,
              "ALTER TABLE sys_product ADD COLUMN auth_mode varchar(32) NOT NULL DEFAULT 'product_secret' COMMENT '认证方式 device_secret/product_secret/addr_only' AFTER ps",
              'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- 旧数据：GH2616 协议没有密钥字段，固定为地址认证；其余保持默认一型一密。
-- 有智云近 30 天的实际登录全部是 uzy_2_ / reg,2，没有 uzy_1_ / reg,1。
UPDATE sys_product SET auth_mode = 'addr_only' WHERE protocol = 'GH2616' AND auth_mode <> 'addr_only';
