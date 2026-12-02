-- "智能控制"页面改名为"智能应用"。依赖 20261129_agent_app_menu_rename.sql（原"智能应用"已先改名为"应用生成"），须在其之后执行。可重复执行。

SET NAMES utf8mb4;

UPDATE sys_menu SET menu_name = '智能应用', update_by = 'admin', update_time = NOW() WHERE perms = 'system:agent:control';
