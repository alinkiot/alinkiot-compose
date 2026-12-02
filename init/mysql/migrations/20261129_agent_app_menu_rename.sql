-- "智能应用"页面改名为"应用生成"。依赖 20261128_agent_menu_rename_reorder.sql，须在其之后执行。可重复执行。

SET NAMES utf8mb4;

UPDATE sys_menu SET menu_name = '应用生成', update_by = 'admin', update_time = NOW() WHERE perms = 'system:agent:app';
