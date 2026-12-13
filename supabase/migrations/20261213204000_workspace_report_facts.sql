-- Reporting facts preserve workspace-wide measurements without exposing task
-- identifiers, titles, descriptions, links or comments.
create view public.workspace_report_facts with (security_barrier = true) as
select i.project_id, i.created_at::date as created_at, i.updated_at::date as updated_at,
  i.due_date::date as due_date, i.status, i.priority, i.issue_type,
  i.approval_status, i.assignee_id, i.estimated_hours,
  count(*)::bigint as task_count
from public.issues i join public.projects p on p.id = i.project_id
where p.workspace_id = public.current_workspace_id()
group by i.project_id, i.created_at::date, i.updated_at::date,
  i.due_date::date, i.status, i.priority, i.issue_type,
  i.approval_status, i.assignee_id, i.estimated_hours;
revoke all on public.workspace_report_facts from public, anon;
grant select on public.workspace_report_facts to authenticated;
