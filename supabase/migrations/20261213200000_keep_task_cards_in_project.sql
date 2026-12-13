-- Task cards contain titles and identifiers. Only project members may read
-- them; workspace-wide summaries must use aggregates instead.
create or replace view public.workspace_issue_cards with (security_barrier = true) as
select i.id, i.project_id, i.title, i.issue_key, i.issue_type, i.status,
  i.board_status, i.priority, i.due_date, i.created_at, i.updated_at,
  i.approval_status, i.assignee_id, i.reporter_id, i.estimated_hours,
  i.story_points, i.labels, i.sprint_id, i.carried_over_count, i.backlog_rank,
  jsonb_build_object('name', p.name, 'key', p.key, 'status', p.status, 'type', p.type) as project,
  jsonb_build_object('name', p.name, 'key', p.key) as projects,
  case when a.user_id is null then null else jsonb_build_object('full_name', a.full_name, 'email', a.email, 'avatar_url', a.avatar_url) end as assignee
from public.issues i
join public.projects p on p.id = i.project_id
left join public.profiles a on a.user_id = i.assignee_id
where p.workspace_id = public.current_workspace_id()
  and public.can_access_project(i.project_id);
