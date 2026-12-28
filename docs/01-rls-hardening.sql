-- ============================================================
-- 安全加固：把访问控制从「前端登录框」转移到「数据库 RLS」
-- ============================================================
--
-- 【当前漏洞】
--   app_state 表的 RLS 对 anon 角色开放了 select/insert/update/delete 全权限。
--   而 publishable key 就明文写在公开的 index.html 里，
--   任何人绕过前端登录框、直接 curl 接口即可读写或删除全部业务数据。
--   实测：读 200 / 写 204 / 删 204。
--
--   根因：把"登录"做在了前端，而没有做在数据层。
--
-- 【本脚本方案】
--   启用 Supabase 原生 Auth（邮箱 + 密码），密码哈希由 Supabase 保管；
--   app_state 的 RLS 只放行 authenticated 角色，并限定 auth.uid() = 指定用户；
--   前端改用真实用户 JWT 访问接口，公开仓库里不再有任何凭据。
--
-- 【执行前提】
--   1. 先在 Dashboard → Authentication → Users 手动创建用户（见第 0 步说明），
--      并记下该用户的 UUID（准备填入第 3 步）。
--   2. 执行前务必备份数据（见文件末尾）。
--
-- 【执行方式】
--   Dashboard → SQL Editor → 新建查询 → 粘贴 → Run
-- ============================================================


-- ------------------------------------------------------------
-- 第 0 步（手动操作，不在 SQL 里）：
--   Dashboard → Authentication → Users → Add user → Create new user
--     Email    : 填你自己的邮箱，例如 charles@example.com
--     Password : 设一个强密码（不要再用 Charles#001）
--     ☑ Auto Confirm User  （必须勾选，否则要收验证邮件才能登录）
--   创建后，把该用户的 UUID 复制下来，填入第 3 步的 AUTHORIZED_USER_UUID。
-- ------------------------------------------------------------


-- ------------------------------------------------------------
-- 第 1 步：确保 RLS 已启用
-- ------------------------------------------------------------
alter table public.app_state enable row level security;

-- ------------------------------------------------------------
-- 第 2 步：删除所有旧的宽松策略
-- ------------------------------------------------------------
-- 逐条 drop，避免命名不完全一致时残留放行规则。
drop policy if exists "Allow anon full access" on public.app_state;
drop policy if exists "Allow all access"          on public.app_state;
drop policy if exists "Public read"               on public.app_state;
drop policy if exists "Allow anon read"           on public.app_state;
drop policy if exists "Allow anon insert"         on public.app_state;
drop policy if exists "Allow anon update"         on public.app_state;
drop policy if exists "Allow anon delete"         on public.app_state;
drop policy if exists "app_state_anon_all"        on public.app_state;
drop policy if exists "app_state_public_read"     on public.app_state;
drop policy if exists "Allow public access"       on public.app_state;

-- ------------------------------------------------------------
-- 第 3 步：建立严格策略 —— 只有已登录的指定用户可以访问
-- ------------------------------------------------------------
-- 把下方 UUID 换成第 0 步创建的用户 UUID。
-- 用 auth.uid() 而非固定值，可确保只有真实登录会话能通过。
create policy "app_state_authorized_user_only"
  on public.app_state
  for all
  to authenticated
  using (
    auth.uid() = '00000000-0000-0000-0000-000000000000'::uuid
  )
  with check (
    auth.uid() = '00000000-0000-0000-0000-000000000000'::uuid
  );

-- ------------------------------------------------------------
-- 第 4 步：验证策略生效
-- ------------------------------------------------------------
-- 4.1 确认 app_state 上不再有任何 anon 策略
select policyname, cmd, roles, qual, with_check
  from pg_policies
 where tablename = 'app_state';

-- 预期：只有一行 app_state_authorized_user_only，roles = {authenticated}
--
-- 4.2 确认匿名访问已被拦截（应返回 401 或 403，而不是 200）
--     把 <KEY> 换成 publishable key，在终端执行：
--
--   curl -i -H "apikey: <KEY>" \
--        "https://wfmlhlrrxdbyhkfydvwi.supabase.co/rest/v1/app_state?id=eq.main&select=id"
--
-- 预期：HTTP 401 或 403
--
-- 4.3 确认登录后可正常访问
--     前端改造上线后，在浏览器登录并保存任务，观察 DevTools Network：
--     app_state 请求应返回 200，且请求头带 Authorization: Bearer <用户 JWT>


-- ============================================================
-- 【备份提醒 —— 务必先做】
-- ============================================================
-- 免费版项目无法下载数据库备份，且数据一旦丢失无法找回。
-- 当前数据规模：66 个任务 / 11 个国家 / 237 条跟进记录。
--
-- 执行前在 Dashboard → SQL Editor 运行并导出结果：
--   select jsonb_pretty(data) from public.app_state where id = 'main';
--
-- 或用 psql 直连导出：
--   pg_dump "$DATABASE_URL" --table=public.app_state > app_state_backup.sql
