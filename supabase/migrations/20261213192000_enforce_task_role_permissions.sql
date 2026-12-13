-- Keep project access tied to the roster, while admins can manage every project.
create or replace function public.can_access_project(_project_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.projects p
    join public.workspace_members wm on wm.workspace_id = p.workspace_id and wm.user_id = auth.uid()
    where p.id = _project_id and (wm.role in ('superadmin','admin') or exists
      (select 1 from public.project_memberships pm where pm.project_id = p.id and pm.user_id = auth.uid())));
$$;

create or replace function public.can_write_issue(_issue_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.issues i
    join public.projects p on p.id = i.project_id
    join public.workspace_members wm on wm.workspace_id = p.workspace_id and wm.user_id = auth.uid()
    where i.id = _issue_id and public.can_access_project(i.project_id) and
      (wm.role in ('superadmin','admin','manager')
       or (wm.role = 'project_lead' and p.lead_id = auth.uid())
       or (wm.role = 'employee' and (i.reporter_id = auth.uid() or i.assignee_id = auth.uid()
         or exists (select 1 from public.issue_assignees ia where ia.issue_id = i.id and ia.user_id = auth.uid())))
       or (wm.role = 'intern' and (i.assignee_id = auth.uid()
         or exists (select 1 from public.issue_assignees ia where ia.issue_id = i.id and ia.user_id = auth.uid())))));
$$;
grant execute on function public.can_write_issue(uuid) to authenticated;

create or replace function public.can_assign_issue(_issue_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.issues i join public.projects p on p.id = i.project_id
    join public.workspace_members wm on wm.workspace_id = p.workspace_id and wm.user_id = auth.uid()
    where i.id = _issue_id and public.can_access_project(i.project_id)
      and (wm.role in ('superadmin','admin','manager') or (wm.role = 'project_lead' and p.lead_id = auth.uid())));
$$;
grant execute on function public.can_assign_issue(uuid) to authenticated;

create policy "Role based task creation" on public.issues as restrictive for insert to authenticated
with check (reporter_id = auth.uid() and public.can_access_project(project_id) and exists
  (select 1 from public.projects p join public.workspace_members wm
    on wm.workspace_id = p.workspace_id and wm.user_id = auth.uid()
   where p.id = project_id and (wm.role in ('superadmin','admin','manager','employee')
     or (wm.role = 'project_lead' and p.lead_id = auth.uid()))));
create policy "Role based task updates" on public.issues as restrictive for update to authenticated
using (public.can_write_issue(id) or (public.can_access_project(project_id) and exists
  (select 1 from public.workspace_members wm where wm.workspace_id = public.current_workspace_id()
    and wm.user_id = auth.uid() and wm.role = 'stakeholder')))
with check (public.can_access_project(project_id));
create policy "Role based task deletes" on public.issues as restrictive for delete to authenticated
using (public.can_assign_issue(id));

create or replace function public.guard_issue_role_edit()
returns trigger language plpgsql security definer set search_path = '' as $$
declare actor_role text; lead_user uuid;
begin
  select wm.role::text, p.lead_id into actor_role, lead_user
  from public.projects p join public.workspace_members wm on wm.workspace_id = p.workspace_id
  where p.id = old.project_id and wm.user_id = auth.uid();
  if auth.uid() is null then return new; end if;
  if old.project_id is distinct from new.project_id or old.reporter_id is distinct from new.reporter_id then
    raise exception 'Task project and reporter cannot be changed';
  end if;
  if old.assignee_id is distinct from new.assignee_id and
    not (actor_role in ('superadmin','admin','manager') or (actor_role = 'project_lead' and lead_user = auth.uid())) then
    raise exception 'Only a project lead or manager can assign work';
  end if;
  if actor_role = 'stakeholder' then
    if old.approval_status is distinct from 'pending_approval' or new.approval_status not in ('approved','rejected')
      or new.approved_by is distinct from auth.uid()
      or (to_jsonb(new) - array['approval_status','approved_by','approved_at','approval_notes','updated_at'])
         is distinct from (to_jsonb(old) - array['approval_status','approved_by','approved_at','approval_notes','updated_at']) then
      raise exception 'Stakeholders may only approve pending content';
    end if;
  elsif actor_role = 'intern' then
    if (to_jsonb(new) - array['status','board_status','logged_hours','updated_at','approval_status','approved_by','approved_at'])
       is distinct from (to_jsonb(old) - array['status','board_status','logged_hours','updated_at','approval_status','approved_by','approved_at']) then
      raise exception 'Interns may only update assigned task progress';
    end if;
  end if;
  return new;
end;
$$;
create trigger guard_issue_role_edit before update on public.issues
for each row execute function public.guard_issue_role_edit();

create policy "Role based task assignments" on public.issue_assignees as restrictive for insert to authenticated
with check (public.can_assign_issue(issue_id));
create policy "Role based assignment removal" on public.issue_assignees as restrictive for delete to authenticated
using (public.can_assign_issue(issue_id));

create policy "Role based media upload" on public.media_library as restrictive for insert to authenticated
with check (user_id = auth.uid() and (project_id is null or public.can_access_project(project_id))
  and exists (select 1 from public.workspace_members wm where wm.user_id = auth.uid()
    and wm.workspace_id = public.current_workspace_id()
    and wm.role in ('superadmin','admin','manager','project_lead','employee')));
