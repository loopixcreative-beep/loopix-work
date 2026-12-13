-- Project settings belong to admins, managers and the project's own lead.
create policy "Role based project edits" on public.projects as restrictive for update to authenticated
using (public.has_workspace_role(workspace_id, 'manager') or
  (lead_id = auth.uid() and exists (select 1 from public.workspace_members wm
    where wm.workspace_id = projects.workspace_id and wm.user_id = auth.uid() and wm.role = 'project_lead')))
with check (public.has_workspace_role(workspace_id, 'manager') or
  (lead_id = auth.uid() and exists (select 1 from public.workspace_members wm
    where wm.workspace_id = projects.workspace_id and wm.user_id = auth.uid() and wm.role = 'project_lead')));

-- Stakeholders and interns may view media, but cannot alter library records.
create policy "Role based media edits" on public.media_library as restrictive for update to authenticated
using (user_id = auth.uid() and exists (select 1 from public.workspace_members wm
  where wm.workspace_id = public.current_workspace_id() and wm.user_id = auth.uid()
    and wm.role in ('superadmin','admin','manager','project_lead','employee')))
with check (user_id = auth.uid() and exists (select 1 from public.workspace_members wm
  where wm.workspace_id = public.current_workspace_id() and wm.user_id = auth.uid()
    and wm.role in ('superadmin','admin','manager','project_lead','employee')));
create policy "Role based media deletes" on public.media_library as restrictive for delete to authenticated
using (user_id = auth.uid() and exists (select 1 from public.workspace_members wm
  where wm.workspace_id = public.current_workspace_id() and wm.user_id = auth.uid()
    and wm.role in ('superadmin','admin','manager','project_lead','employee')));
