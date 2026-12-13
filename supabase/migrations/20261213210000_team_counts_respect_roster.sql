-- A removed member's old assignment must not count as current project work.
create or replace view public.workspace_team_weekly_task_counts with (security_barrier = true) as
with assigned as (
  select i.id as issue_id, i.assignee_id as user_id from public.issues i where i.assignee_id is not null
  union
  select ia.issue_id, ia.user_id from public.issue_assignees ia
), scoped as (
  select a.user_id, i.status, i.updated_at
  from assigned a join public.issues i on i.id = a.issue_id
  join public.projects p on p.id = i.project_id
  join public.workspace_members wm on wm.workspace_id = p.workspace_id and wm.user_id = a.user_id
  where p.workspace_id = public.current_workspace_id()
    and (wm.role in ('superadmin','admin') or exists
      (select 1 from public.project_memberships pm where pm.project_id = p.id and pm.user_id = a.user_id))
)
select user_id,
  case when status = 'review' then 'in_progress' else status::text end as status,
  count(*)::bigint as task_count
from scoped
where status in ('to_do','in_progress','review')
  or (status = 'done' and updated_at >=
    (date_trunc('week', now() at time zone 'Asia/Kathmandu') at time zone 'Asia/Kathmandu'))
group by user_id, case when status = 'review' then 'in_progress' else status::text end;

create or replace view public.workspace_team_project_counts with (security_barrier = true) as
with involved as (
  select wm.user_id, p.id as project_id
  from public.workspace_members wm join public.projects p on p.workspace_id = wm.workspace_id
  where wm.workspace_id = public.current_workspace_id()
    and wm.role in ('superadmin','admin') and p.status <> 'closed'
  union
  select pm.user_id, p.id from public.project_memberships pm
  join public.projects p on p.id = pm.project_id
  where p.workspace_id = public.current_workspace_id() and p.status <> 'closed'
)
select user_id, count(distinct project_id)::bigint as project_count
from involved group by user_id;
