SET NAMES utf8mb4;

-- 只给已经执行过 20261223_auth_device.sql 旧版（pk 是从 auth_config 生成的列）的库用，例如有智云。
-- 新库直接用最新的 20261223_auth_device.sql，不需要这个脚本。
--
-- 把 sys_auth_device.pk 改成普通列：不为空、唯一，不管哪种认证方式每条记录都有。
--   1. 生成列改成普通列，已有 pk 值保留
--   2. 没有 pk 的记录（一机一密、地址认证、没设密钥的一型一密）补一个 8 位 pk
--   3. auth_config 里去掉 pk，只留 ps
--   4. pk 改为 NOT NULL；唯一索引 uk_pk 保持不变
-- 必须和支持 pk 普通列的后端一起上线（main-0.0.46 起）。
-- 执行前备份 sys_auth_device。

SET @is_gen = (SELECT COUNT(*) FROM information_schema.COLUMNS
               WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sys_auth_device' AND COLUMN_NAME = 'pk'
                 AND EXTRA LIKE '%GENERATED%');
SET @ddl = IF(@is_gen = 1,
              "ALTER TABLE sys_auth_device MODIFY COLUMN pk varchar(60) NULL COMMENT '产品 Key，每条记录都有，唯一'",
              'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

UPDATE sys_auth_device SET pk = LEFT(MD5(CONCAT(id, '-', UUID())), 8) WHERE pk IS NULL OR pk = '';

UPDATE sys_auth_device SET auth_config = JSON_REMOVE(auth_config, '$.pk')
WHERE JSON_CONTAINS_PATH(auth_config, 'one', '$.pk');

ALTER TABLE sys_auth_device MODIFY COLUMN pk varchar(60) NOT NULL COMMENT '产品 Key，每条记录都有，唯一';
