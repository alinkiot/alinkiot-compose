SET NAMES utf8mb4;

-- sys_product 删除 pk、ps 两列（可重复执行：索引、列存在才删）。
-- 产品密钥只在登录方式表 sys_auth_device（pk 列、auth_config.ps），
-- 新版 alinkiot 不再读写产品表的 pk / ps，也不再回退到产品表鉴权。
--
-- 上线顺序（不能反）：
--   1. 部署新版 alinkiot（本次提交之后的版本），确认运行正常；
--   2. 执行本脚本；
--   3. 重启 alinkiot（清掉产品缓存）。
--   旧版程序还在 SELECT / UPDATE 这两列，先删列会报错。
-- 删列不可恢复，执行前先备份 sys_product（建议 mysqldump 单表）。
-- pk / ps 上如果有索引（唯一索引或普通索引），先删索引再删列。
-- 按 information_schema.STATISTICS 里包含这两列的索引逐个判断，不依赖索引名；
-- 含 pk / ps 的联合索引会整个删掉。

SET @idx = (SELECT GROUP_CONCAT(DISTINCT CONCAT('DROP INDEX `', INDEX_NAME, '`') SEPARATOR ', ')
            FROM information_schema.STATISTICS
            WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sys_product'
              AND COLUMN_NAME IN ('pk', 'ps') AND INDEX_NAME <> 'PRIMARY');
SET @ddl = IF(@idx IS NOT NULL, CONCAT('ALTER TABLE sys_product ', @idx), 'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @has_col = (SELECT COUNT(*) FROM information_schema.COLUMNS
                WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sys_product' AND COLUMN_NAME = 'pk');
SET @ddl = IF(@has_col > 0, 'ALTER TABLE sys_product DROP COLUMN `pk`', 'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @has_col = (SELECT COUNT(*) FROM information_schema.COLUMNS
                WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sys_product' AND COLUMN_NAME = 'ps');
SET @ddl = IF(@has_col > 0, 'ALTER TABLE sys_product DROP COLUMN `ps`', 'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;
