SET NAMES utf8mb4;
-- 登录方式增加通讯协议 transport（字典 iot_auth_transport）
SET @has_col = (SELECT COUNT(*) FROM information_schema.COLUMNS
                WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sys_auth_device' AND COLUMN_NAME = 'transport');
SET @ddl = IF(@has_col = 0,
              "ALTER TABLE sys_auth_device ADD COLUMN transport varchar(32) NOT NULL DEFAULT '' COMMENT '通讯协议（字典 iot_auth_transport）' AFTER protocol",
              'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

INSERT INTO sys_dict_type (dict_name, dict_type, status, create_by, create_time, remark)
SELECT '通讯协议', 'iot_auth_transport', '0', 'admin', NOW(), '登录方式的通讯协议'
FROM DUAL WHERE NOT EXISTS (SELECT 1 FROM sys_dict_type WHERE dict_type = 'iot_auth_transport');

INSERT INTO sys_dict_data (dict_sort, dict_label, dict_value, dict_type, list_class, is_default, status, create_by, create_time)
SELECT v.s, v.l, v.v, 'iot_auth_transport', 'primary', 'N', '0', 'admin', NOW()
FROM (SELECT 1 s, '标准 MQTT3.1/5.0' l, 'mqtt' v UNION ALL
      SELECT 2, '有智云TCP协议', 'uzy_tcp' UNION ALL
      SELECT 3, '自定义协议', 'custom') v
WHERE NOT EXISTS (SELECT 1 FROM sys_dict_data d WHERE d.dict_type = 'iot_auth_transport' AND d.dict_value = v.v);
