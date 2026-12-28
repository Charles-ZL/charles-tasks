-- ============================================================
-- RLS 加固脚本（只需填邮箱版）
--
-- 整段复制粘贴到 Supabase Dashboard → SQL Editor → Run
--
-- 唯一需要你修改的地方：把 YOUR_EMAIL 替换成你自己的邮箱，
-- 出现两次（下面标了 <<< 改这里）。
-- ============================================================


-- ------------------------------------------------------------
-- 第 1 段：备份数据（建议先单独跑一次，把结果复制保存）
-- ------------------------------------------------------------
-- 免费版无法下载数据库备份，数据丢了找不回。
-- 当前数据：66 个任务 / 11 个国家 / 237 条跟进记录。
select jsonb_pretty(data) from public.app_state where id = 'main';


-- ------------------------------------------------------------
-- 第 2 段：执行加固（真正生效的部分）
-- ------------------------------------------------------------

-- 2.1 确认 RLS 已开启
alter table public.app_state enable row level security;

-- 2.2 删除所有旧的宽松策略
--     逐条 drop，避免命名不完全一致时残留放行规则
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
drop policy if exists "app_state_authorized_user_only" on public.app_state;

-- 2.3 建立严格策略
--     判定逻辑：请求必须来自已登录用户，且该用户的邮箱
--     与你下面填写的邮箱完全一致。
--     auth.jwt() 读取的是当前请求携带的 JWT 声明，
--     攻击者伪造不了 —— 网关会校验签名。
--
--     <<< 改这里：把 YOUR_EMAIL 换成你的邮箱 >>> ↓↓↓
create policy "app_state_authorized_user_only"
  on public.app_state
  for all
  to authenticated
  using (
    (auth.jwt() ->> 'email') = 'YOUR_EMAIL'
  )
  with check (
    (auth.jwt() ->> 'email') = 'YOUR_EMAIL'
  );


-- ------------------------------------------------------------
-- 第 3 段：验证（跑完看结果）
-- ------------------------------------------------------------
-- 预期只返回一行，roles 里是 authenticated
select policyname, cmd, roles, qual
  from pg_policies
 where tablename = 'app_state';

-- 如果返回多行，说明有残留策略，
-- 把多出来的 policyname 补进 2.2 的 drop 语句，重跑第 2 段。
