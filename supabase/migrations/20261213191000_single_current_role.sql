-- Preserve the most recently assigned legacy role, without demoting a
-- superadmin or an already explicit newer workspace role such as intern.
with latest as (
  select distinct on (user_id) user_id, role::text as role
  from public.user_roles order by user_id, created_at desc, id desc
)
update public.workspace_members wm set role = latest.role::public.workspace_role
from latest where wm.user_id = latest.user_id and wm.role = 'employee'
  and latest.role <> 'employee';

delete from public.user_roles older using public.user_roles newer
where older.user_id = newer.user_id
  and (older.created_at, older.id) < (newer.created_at, newer.id);
create unique index if not exists user_roles_one_current_role on public.user_roles(user_id);

create or replace function public.has_workspace_role(_workspace_id uuid, _min_role public.workspace_role)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.workspace_members wm
    where wm.workspace_id = _workspace_id and wm.user_id = auth.uid()
      and case wm.role::text
        when 'superadmin' then 4 when 'admin' then 3 when 'manager' then 2
        when 'project_lead' then 1 when 'employee' then 1
        when 'intern' then 1 when 'stakeholder' then 1 else 0 end
      >= case _min_role::text
        when 'superadmin' then 4 when 'admin' then 3 when 'manager' then 2
        when 'project_lead' then 1 when 'employee' then 1
        when 'intern' then 1 when 'stakeholder' then 1 else 5 end
  );
$$;

create or replace function public.has_role(_user_id uuid, _role public.app_role)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.workspace_members wm
    where wm.user_id = _user_id and wm.workspace_id = public.current_workspace_id()
      and (wm.role::text = _role::text or
        (wm.role = 'superadmin' and _role::text = 'admin')));
$$;

create or replace function public.keep_workspace_role_safe()
returns trigger language plpgsql security definer set search_path = '' as $$
declare actor_role text;
begin
  if old.role is not distinct from new.role then return new; end if;
  select wm.role::text into actor_role from public.workspace_members wm
    where wm.workspace_id = old.workspace_id and wm.user_id = auth.uid();
  if auth.uid() is not null and (
    (old.role = 'superadmin' or new.role = 'superadmin') and actor_role <> 'superadmin'
    or old.user_id = auth.uid()
  ) then raise exception 'Only a different superadmin can change this role'; end if;
  return new;
end;
$$;
create trigger keep_workspace_role_safe before update of role on public.workspace_members
for each row execute function public.keep_workspace_role_safe();

create or replace function public.sync_legacy_user_role()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.user_roles(user_id,role)
  values (new.user_id, case when new.role = 'superadmin' then 'admin'::public.app_role else new.role::text::public.app_role end)
  on conflict (user_id) do update set role = excluded.role, created_at = now();
  return null;
end;
$$;
create trigger sync_legacy_user_role after insert or update of role on public.workspace_members
for each row execute function public.sync_legacy_user_role();

insert into public.user_roles(user_id,role)
select wm.user_id, case when wm.role = 'superadmin' then 'admin'::public.app_role else wm.role::text::public.app_role end
from public.workspace_members wm
on conflict (user_id) do update set role = excluded.role, created_at = now();
revoke insert, update, delete on public.user_roles from authenticated;

-- Workspace managers can start projects; only admins can delete them.
drop policy if exists "Superadmins create projects" on public.projects;
create policy "Managers create projects" on public.projects as restrictive for insert to authenticated
with check (created_by = auth.uid() and public.has_workspace_role(workspace_id, 'manager'));
create policy "Admins delete projects" on public.projects as restrictive for delete to authenticated
using (public.has_workspace_role(workspace_id, 'admin'));

-- An admin can maintain the roster; superadmins retain full authority.
drop policy if exists "Superadmins add project members" on public.project_memberships;
drop policy if exists "Superadmins remove project members" on public.project_memberships;
create policy "Admins add project members" on public.project_memberships for insert to authenticated
with check (exists (select 1 from public.projects p where p.id = project_id
  and public.has_workspace_role(p.workspace_id, 'admin')
  and exists (select 1 from public.workspace_members target
    where target.workspace_id = p.workspace_id and target.user_id = project_memberships.user_id)));
create policy "Admins remove project members" on public.project_memberships for delete to authenticated
using (exists (select 1 from public.projects p where p.id = project_id
  and public.has_workspace_role(p.workspace_id, 'admin')));
