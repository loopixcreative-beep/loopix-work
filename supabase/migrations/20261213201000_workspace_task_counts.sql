-- Workspace members may see counts by project and status without receiving
-- task identifiers or task content from projects outside their roster.
create view public.workspace_project_task_counts with (security_barrier = true) as
select i.project_id, i.status, count(*)::bigint as task_count
from public.issues i join public.projects p on p.id = i.project_id
where p.workspace_id = public.current_workspace_id()
group by i.project_id, i.status;
revoke all on public.workspace_project_task_counts from public, anon;
grant select on public.workspace_project_task_counts to authenticated;
