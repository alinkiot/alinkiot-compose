SET NAMES utf8mb4;

-- sys_product 删除 protocol、auth_mode、auto_register、net_type 四列（可重复执行：列存在才删）。
-- 这四项已拆到登录方式表 sys_auth_device（protocol / auth_mode / auto_register / transport），
-- 新版 alinkiot 只读授权记录，不再读写产品表这几列。
--
-- 上线顺序（不能反）：
--   1. 先确认 sys_auth_device 已迁移完（每个在用的产品 owner 都有记录，含 protocol / auth_mode / auto_register）；
--   2. 部署新版 alinkiot（本次提交之后的版本），确认运行正常；
--   3. 最后执行本脚本。旧版（如 main-0.0.54）的程序还在 SELECT / INSERT 这几列，先删列会报错。
-- 删列不可恢复，执行前先备份 sys_product。
-- pk、ps 列见 20261228_product_drop_pk_ps.sql。

SET @has_col = (SELECT COUNT(*) FROM information_schema.COLUMNS
                WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sys_product' AND COLUMN_NAME = 'protocol');
SET @ddl = IF(@has_col > 0, 'ALTER TABLE sys_product DROP COLUMN `protocol`', 'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @has_col = (SELECT COUNT(*) FROM information_schema.COLUMNS
                WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sys_product' AND COLUMN_NAME = 'auth_mode');
SET @ddl = IF(@has_col > 0, 'ALTER TABLE sys_product DROP COLUMN `auth_mode`', 'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @has_col = (SELECT COUNT(*) FROM information_schema.COLUMNS
                WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sys_product' AND COLUMN_NAME = 'auto_register');
SET @ddl = IF(@has_col > 0, 'ALTER TABLE sys_product DROP COLUMN `auto_register`', 'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @has_col = (SELECT COUNT(*) FROM information_schema.COLUMNS
                WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sys_product' AND COLUMN_NAME = 'net_type');
SET @ddl = IF(@has_col > 0, 'ALTER TABLE sys_product DROP COLUMN `net_type`', 'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;
