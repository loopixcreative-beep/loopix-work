create view public.workspace_deadline_counts with (security_barrier = true) as
select i.project_id, i.due_date::date as due_day, count(*)::bigint as task_count
from public.issues i join public.projects p on p.id = i.project_id
where p.workspace_id = public.current_workspace_id()
  and i.status <> 'done' and i.due_date is not null
group by i.project_id, i.due_date::date;
revoke all on public.workspace_deadline_counts from public, anon;
grant select on public.workspace_deadline_counts to authenticated;
