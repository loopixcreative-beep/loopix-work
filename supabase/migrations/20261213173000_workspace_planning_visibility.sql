-- Restore workspace reads for shared planning surfaces. Writes still require
-- an explicit project roster entry; task detail rows remain roster protected.
do $$
declare item text;
begin
  foreach item in array array['sprints', 'calendar_entries', 'media_library'] loop
    execute format('drop policy if exists "Project roster boundary" on public.%I', item);
    execute format('create policy "Project roster writes" on public.%I as restrictive for insert to authenticated with check (project_id is null or public.can_access_project(project_id))', item);
    execute format('create policy "Project roster updates" on public.%I as restrictive for update to authenticated using (project_id is null or public.can_access_project(project_id)) with check (project_id is null or public.can_access_project(project_id))', item);
    execute format('create policy "Project roster deletes" on public.%I as restrictive for delete to authenticated using (project_id is null or public.can_access_project(project_id))', item);
  end loop;
end;
$$;

drop policy if exists "Sprint history roster boundary" on public.sprint_task_history;
create policy "Sprint history writes" on public.sprint_task_history as restrictive
for insert to authenticated with check (exists (
  select 1 from public.sprints s where s.id = sprint_id and public.can_access_project(s.project_id)
));
create policy "Sprint history updates" on public.sprint_task_history as restrictive
for update to authenticated using (exists (
  select 1 from public.sprints s where s.id = sprint_id and public.can_access_project(s.project_id)
)) with check (exists (
  select 1 from public.sprints s where s.id = sprint_id and public.can_access_project(s.project_id)
));
create policy "Sprint history deletes" on public.sprint_task_history as restrictive
for delete to authenticated using (exists (
  select 1 from public.sprints s where s.id = sprint_id and public.can_access_project(s.project_id)
));

-- A safe task card is enough for workspace dashboards, boards and calendars.
-- Description, approval notes, links and comments are absent by design.
create view public.workspace_issue_cards with (security_barrier = true) as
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
where p.workspace_id = public.current_workspace_id();
revoke all on public.workspace_issue_cards from public, anon;
grant select on public.workspace_issue_cards to authenticated;
