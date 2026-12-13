-- Reports need team hours, not private time-log descriptions or task details.
create view public.workspace_time_log_totals with (security_barrier = true) as
select t.user_id, t.logged_date, sum(t.hours_logged) as hours_logged
from public.time_logs t
join public.issues i on i.id = t.issue_id
join public.projects p on p.id = i.project_id
where p.workspace_id = public.current_workspace_id()
group by t.user_id, t.logged_date;
revoke all on public.workspace_time_log_totals from public, anon;
grant select on public.workspace_time_log_totals to authenticated;
