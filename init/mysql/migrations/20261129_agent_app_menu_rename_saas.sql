-- "应用生成"页面改名为"SaaS生成"。依赖 20261129_agent_app_menu_rename.sql，须在其之后执行。可重复执行。

SET NAMES utf8mb4;

UPDATE sys_menu SET menu_name = 'SaaS生成', update_by = 'admin', update_time = NOW() WHERE perms = 'system:agent:app';
