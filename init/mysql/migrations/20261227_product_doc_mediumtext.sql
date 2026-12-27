SET NAMES utf8mb4;

-- sys_product.doc（产品描述，前端存 Markdown）：
--   varchar(255) CHARACTER SET utf8 NOT NULL DEFAULT ''  ->  MEDIUMTEXT CHARACTER SET utf8mb4 NULL
-- 原因：255 字符放不下 Markdown；utf8(utf8mb3) 存不了 emoji。
-- 可重复执行：MODIFY 到同一定义是幂等的；已有数据（含空串 ''）原样保留，不会变成 NULL。
-- 兼容：程序连接用 utf8mb4（mysql-otp 握手字符集），不用改连接配置；
--      旧版 alinkiot 读写 doc 仍可用（POST 不带 doc 时落 NULL，GET 返回 null）。
-- 执行前建议备份 sys_product。表本身的默认字符集不动，只改这一列。

ALTER TABLE sys_product
  MODIFY COLUMN `doc` MEDIUMTEXT CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci NULL COMMENT '产品描述（Markdown）';
