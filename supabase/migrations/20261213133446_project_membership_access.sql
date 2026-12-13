-- Project access is an explicit roster, independent of task assignments.
create table public.project_memberships (
  project_id uuid not null references public.projects(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  added_at timestamptz not null default now(),
  primary key (project_id, user_id)
);
create index project_memberships_user_id_idx on public.project_memberships(user_id);

-- Preserve access for people already involved in a project. New workspace
-- members receive no project access until a superadmin adds them.
insert into public.project_memberships(project_id, user_id)
select p.id, involved.user_id
from public.projects p
cross join lateral (
  select p.created_by as user_id union select p.lead_id
  union select i.assignee_id from public.issues i where i.project_id = p.id
  union select ia.user_id from public.issues i join public.issue_assignees ia on ia.issue_id = i.id where i.project_id = p.id
  union select pr.user_id from public.project_invitations pi join public.profiles pr on lower(pr.email) = lower(pi.email)
    where pi.project_id = p.id and pi.status = 'accepted'
) involved
join public.workspace_members wm on wm.user_id = involved.user_id and wm.workspace_id = p.workspace_id
where involved.user_id is not null
on conflict do nothing;

create or replace function public.can_access_project(_project_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.projects p
    join public.workspace_members wm on wm.workspace_id = p.workspace_id and wm.user_id = auth.uid()
    where p.id = _project_id
      and (wm.role = 'superadmin' or exists (
        select 1 from public.project_memberships pm
        where pm.project_id = p.id and pm.user_id = auth.uid()
      ))
  );
$$;
grant execute on function public.can_access_project(uuid) to authenticated;

alter table public.project_memberships enable row level security;
create policy "Project members see roster" on public.project_memberships for select to authenticated
  using (public.can_access_project(project_id));
create policy "Superadmins add project members" on public.project_memberships for insert to authenticated
  with check (exists (select 1 from public.projects p join public.workspace_members wm
    on wm.workspace_id = p.workspace_id where p.id = project_id and wm.user_id = auth.uid()
    and wm.role = 'superadmin' and exists (select 1 from public.workspace_members target
      where target.workspace_id = p.workspace_id and target.user_id = project_memberships.user_id)));
create policy "Superadmins remove project members" on public.project_memberships for delete to authenticated
  using (exists (select 1 from public.projects p join public.workspace_members wm
    on wm.workspace_id = p.workspace_id where p.id = project_id and wm.user_id = auth.uid()
    and wm.role = 'superadmin'));

-- The creator and lead are included as soon as a project is made. Later
-- removal from the roster still takes effect immediately.
create function public.include_new_project_owners() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.project_memberships(project_id, user_id)
  select new.id, wm.user_id from public.workspace_members wm
  where wm.workspace_id = new.workspace_id and wm.user_id in (new.created_by, new.lead_id)
  on conflict do nothing;
  return new;
end;
$$;
create trigger include_new_project_owners after insert on public.projects
for each row execute function public.include_new_project_owners();

-- A workspace member may see the project card, but project changes and all
-- project content require an active roster entry or superadmin role.
create policy "Project edits require membership" on public.projects as restrictive
  for update to authenticated using (public.can_access_project(id))
  with check (public.can_access_project(id));
create policy "Superadmins create projects" on public.projects as restrictive
  for insert to authenticated
  with check (created_by = auth.uid() and public.has_workspace_role(workspace_id, 'superadmin'));
create policy "Project deletes require membership" on public.projects as restrictive
  for delete to authenticated using (public.can_access_project(id));

do $$
declare item record;
begin
  for item in
    select c.table_name from information_schema.columns c
    join pg_class t on t.relname = c.table_name
    join pg_namespace n on n.oid = t.relnamespace and n.nspname = 'public'
    where c.table_schema = 'public' and c.column_name = 'project_id'
      and t.relrowsecurity and c.table_name not in ('projects', 'project_memberships')
  loop
    execute format('create policy "Project roster boundary" on public.%I as restrictive for all to authenticated using (project_id is null or public.can_access_project(project_id)) with check (project_id is null or public.can_access_project(project_id))', item.table_name);
  end loop;
end;
$$;

-- Tables whose project is reached through an issue, sprint or ledger.
create policy "Issue comments roster boundary" on public.comments as restrictive for all to authenticated
  using (exists (select 1 from public.issues i where i.id = issue_id and public.can_access_project(i.project_id)))
  with check (exists (select 1 from public.issues i where i.id = issue_id and public.can_access_project(i.project_id)));
create policy "Issue time logs roster boundary" on public.time_logs as restrictive for all to authenticated
  using (exists (select 1 from public.issues i where i.id = issue_id and public.can_access_project(i.project_id)))
  with check (exists (select 1 from public.issues i where i.id = issue_id and public.can_access_project(i.project_id)));
create policy "Issue assignees roster boundary" on public.issue_assignees as restrictive for all to authenticated
  using (exists (select 1 from public.issues i where i.id = issue_id and public.can_access_project(i.project_id)))
  with check (exists (select 1 from public.issues i where i.id = issue_id and public.can_access_project(i.project_id)));
create policy "Sprint issues roster boundary" on public.sprint_issues as restrictive for all to authenticated
  using (exists (select 1 from public.sprints s where s.id = sprint_id and public.can_access_project(s.project_id)))
  with check (exists (select 1 from public.sprints s where s.id = sprint_id and public.can_access_project(s.project_id)));
create policy "Sprint history roster boundary" on public.sprint_task_history as restrictive for all to authenticated
  using (exists (select 1 from public.sprints s where s.id = sprint_id and public.can_access_project(s.project_id)))
  with check (exists (select 1 from public.sprints s where s.id = sprint_id and public.can_access_project(s.project_id)));

do $$
declare item record;
begin
  for item in
    select table_name from information_schema.columns
    where table_schema = 'public' and column_name = 'ledger_id'
      and table_name in ('account_transactions', 'account_statements',
        'account_transaction_audit', 'account_obligations', 'account_obligation_audit')
  loop
    execute format('create policy "Account project roster boundary" on public.%I as restrictive for all to authenticated using (exists (select 1 from public.account_ledgers l where l.id = ledger_id and (l.project_id is null or public.can_access_project(l.project_id)))) with check (exists (select 1 from public.account_ledgers l where l.id = ledger_id and (l.project_id is null or public.can_access_project(l.project_id))))', item.table_name);
  end loop;
end;
$$;

create policy "Statement files roster boundary" on storage.objects as restrictive for all to authenticated
  using (bucket_id <> 'account-statements' or exists (
    select 1 from public.account_ledgers l
    where l.id::text = (storage.foldername(name))[1]
      and (l.project_id is null or public.can_access_project(l.project_id))
  ))
  with check (bucket_id <> 'account-statements' or exists (
    select 1 from public.account_ledgers l
    where l.id::text = (storage.foldername(name))[1]
      and (l.project_id is null or public.can_access_project(l.project_id))
  ));

-- Assignments cannot silently add a person to a project. The superadmin
-- must add them to the roster first.
create function public.check_project_assignee() returns trigger
language plpgsql security definer set search_path = '' as $$
declare target_project uuid;
declare target_user uuid;
begin
  if tg_table_name = 'issues' then
    if tg_op = 'UPDATE' then
      if new.assignee_id is not distinct from old.assignee_id
        and new.project_id is not distinct from old.project_id then return new; end if;
    end if;
    target_project := new.project_id;
    target_user := new.assignee_id;
  else
    if tg_op = 'UPDATE' then
      if new.user_id is not distinct from old.user_id
        and new.issue_id is not distinct from old.issue_id then return new; end if;
    end if;
    select i.project_id into target_project from public.issues i where i.id = new.issue_id;
    target_user := new.user_id;
  end if;
  if target_user is not null and not exists (
    select 1 from public.projects p
    join public.workspace_members wm on wm.workspace_id = p.workspace_id and wm.user_id = target_user
    where p.id = target_project and (wm.role = 'superadmin' or exists (
      select 1 from public.project_memberships pm
      where pm.project_id = p.id and pm.user_id = target_user
    ))
  ) then
    raise exception 'Add this person to the project team before assigning work';
  end if;
  return new;
end;
$$;
revoke all on function public.check_project_assignee() from public, anon, authenticated;
create trigger check_issue_project_assignee before insert or update of assignee_id, project_id
on public.issues for each row execute function public.check_project_assignee();
create trigger check_multi_project_assignee before insert or update of user_id, issue_id
on public.issue_assignees for each row execute function public.check_project_assignee();
