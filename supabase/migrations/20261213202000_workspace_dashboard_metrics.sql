-- Workspace dashboard charts use aggregates without task content or IDs.
create view public.workspace_dashboard_metrics with (security_barrier = true) as
with scoped as (
  select i.* from public.issues i join public.projects p on p.id = i.project_id
  where p.workspace_id = public.current_workspace_id()
)
select 'priority'::text as metric, priority::text as bucket, null::uuid as project_id, null::uuid as user_id, count(*)::bigint as task_count from scoped group by priority
union all select 'type', issue_type::text, null::uuid, null::uuid, count(*)::bigint from scoped group by issue_type
union all select 'created_day', created_at::date::text, null::uuid, null::uuid, count(*)::bigint from scoped group by created_at::date
union all select 'completed_day', updated_at::date::text, null::uuid, null::uuid, count(*)::bigint from scoped where status = 'done' group by updated_at::date
union all select 'workload', status::text, null::uuid, assignee_id, count(*)::bigint from scoped where assignee_id is not null group by assignee_id, status
union all select 'overdue_project', '', project_id, null::uuid, count(*)::bigint from scoped where due_date < now() and status <> 'done' group by project_id
union all select 'overdue_member', '', null::uuid, assignee_id, count(*)::bigint from scoped where assignee_id is not null and due_date < now() and status <> 'done' group by assignee_id;
revoke all on public.workspace_dashboard_metrics from public, anon;
grant select on public.workspace_dashboard_metrics to authenticated;
