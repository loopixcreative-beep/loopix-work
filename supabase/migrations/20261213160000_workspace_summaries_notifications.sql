-- Only aggregate workspace figures leave this SECURITY DEFINER function.
-- Project rows, task titles, and financial entries remain behind their RLS policies.
alter type public.workspace_role add value if not exists 'intern';

create or replace function public.has_workspace_role(_workspace_id uuid, _min_role public.workspace_role)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.workspace_members
    where workspace_id = _workspace_id and user_id = auth.uid()
      and case role::text
        when 'superadmin' then 4 when 'admin' then 3 when 'manager' then 2
        when 'employee' then 1 when 'intern' then 1 else 0 end
      >= case _min_role::text
        when 'superadmin' then 4 when 'admin' then 3 when 'manager' then 2
        when 'employee' then 1 when 'intern' then 1 else 5 end
  );
$$;

create or replace function public.workspace_overview()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare ws uuid;
declare result jsonb;
begin
  ws := public.current_workspace_id();
  if ws is null then raise exception 'Workspace membership required'; end if;
  select jsonb_build_object(
    'projects', (select count(*) from public.projects p where p.workspace_id = ws),
    'active_projects', (select count(*) from public.projects p where p.workspace_id = ws and p.status <> 'closed'),
    'tasks', (select count(*) from public.issues i join public.projects p on p.id = i.project_id where p.workspace_id = ws),
    'completed_tasks', (select count(*) from public.issues i join public.projects p on p.id = i.project_id where p.workspace_id = ws and i.status = 'done'),
    'members', (select count(*) from public.workspace_members wm where wm.workspace_id = ws),
    'income', (select coalesce(sum(t.amount), 0) from public.account_transactions t join public.account_ledgers l on l.id = t.ledger_id where l.workspace_id = ws and t.type = 'income'),
    'expenses', (select coalesce(sum(t.amount), 0) from public.account_transactions t join public.account_ledgers l on l.id = t.ledger_id where l.workspace_id = ws and t.type = 'expense'),
    'currency', (select coalesce(max(l.currency), 'NPR') from public.account_ledgers l where l.workspace_id = ws)
  ) into result;
  return result;
end;
$$;
revoke all on function public.workspace_overview() from public, anon;
grant execute on function public.workspace_overview() to authenticated;

-- The recipient is fixed by the roster row, so clients cannot address others.
create or replace function public.notify_project_membership()
returns trigger language plpgsql security definer set search_path = '' as $$
declare project_name text;
declare target_project uuid;
declare target_user uuid;
begin
  if tg_op = 'INSERT' then
    target_project := new.project_id; target_user := new.user_id;
  else
    target_project := old.project_id; target_user := old.user_id;
  end if;
  select p.name into project_name from public.projects p where p.id = target_project;
  if project_name is null then return null; end if;
  insert into public.notifications(user_id, type, title, message, link, metadata)
  values (
    target_user,
    case when tg_op = 'INSERT' then 'project_added' else 'project_removed' end,
    case when tg_op = 'INSERT' then 'Added to a project' else 'Removed from a project' end,
    case when tg_op = 'INSERT' then 'You have been added to ' || project_name || '. You can now open this project.'
         else 'You have been removed from ' || project_name || '. Its details are no longer available to you.' end,
    '/app/projects/' || target_project::text,
    jsonb_build_object('project_id', target_project)
  );
  return null;
end;
$$;
revoke all on function public.notify_project_membership() from public, anon, authenticated;
create trigger notify_project_membership_change after insert or delete on public.project_memberships
for each row execute function public.notify_project_membership();
