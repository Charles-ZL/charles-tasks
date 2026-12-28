-- ============================================================
-- RLS 加固脚本（免改 UUID 版）
--
-- 用法：把下方 PLACEHOLDER_UUID 替换成你的用户 UUID，
--       整段粘进 Supabase Dashboard → SQL Editor → Run
--
-- 如果不想找 UUID：先单独执行文末的"查询 UUID"小节，
-- 拿到结果后填回来再执行主脚本。
-- ============================================================


-- ------------------------------------------------------------
-- 【第一步】单独执行本节，拿到你的用户 UUID
-- ------------------------------------------------------------
-- 结果里会有一列 user_id，把它填到下面主脚本的 PLACEHOLDER_UUID。
-- （如果你还没在 Authentication → Users 创建用户，先去创建，
--   必须勾选 Auto Confirm User）
select id as user_id, email, created_at
  from auth.users
 order by created_at desc;


-- ------------------------------------------------------------
-- 【第二步】把下面这整段粘进 SQL Editor 执行
-- ------------------------------------------------------------

-- 1) 确保 RLS 已开启
alter table public.app_state enable row level security;

-- 2) 删除所有旧的宽松策略
--    逐条 drop，避免命名不完全一致时残留放行规则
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

-- 3) 建立严格策略：只有已登录的指定用户可读写
--    ↓↓↓ 把 PLACEHOLDER_UUID 换成你的用户 UUID ↓↓↓
create policy "app_state_authorized_user_only"
  on public.app_state
  for all
  to authenticated
  using (
    auth.uid() = 'PLACEHOLDER_UUID'::uuid
  )
  with check (
    auth.uid() = 'PLACEHOLDER_UUID'::uuid
  );


-- ------------------------------------------------------------
-- 【第三步】检查结果
-- ------------------------------------------------------------
-- 预期只返回一行，且 roles = {authenticated}
select policyname, cmd, roles, qual
  from pg_policies
 where tablename = 'app_state';

-- 如果返回多行，说明还有残留的宽松策略，
-- 把多出来的策略名补进上面的 drop 语句再执行一次。


-- ============================================================
-- 【重要】执行前请先备份数据
-- ============================================================
-- 免费版无法下载数据库备份，数据丢失无法找回。
-- 当前数据：66 个任务 / 11 个国家 / 237 条跟进记录。
--
-- 备份方法（SQL Editor 执行后，把结果复制保存）：
--   select jsonb_pretty(data) from public.app_state where id = 'main';
