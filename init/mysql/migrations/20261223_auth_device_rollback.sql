SET NAMES utf8mb4;

-- 回滚 20261223_auth_device.sql：删除 sys_device.auth_id 和 sys_auth_device。
-- 第 1 步没有改产品表，回滚后产品表的鉴权字段仍是原样。
-- 注意：会丢掉迁移后在 sys_auth_device 里新增或修改的登录方式，执行前先备份这张表。

SET @has_col = (SELECT COUNT(*) FROM information_schema.COLUMNS
                WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sys_device' AND COLUMN_NAME = 'auth_id');
SET @ddl = IF(@has_col = 1, 'ALTER TABLE sys_device DROP KEY idx_auth_id, DROP COLUMN auth_id', 'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

DROP TABLE IF EXISTS sys_auth_device;
