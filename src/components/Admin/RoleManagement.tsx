import { useEffect, useState } from 'react';
import { Shield } from 'lucide-react';
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card';
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import { Badge } from '@/components/ui/badge';
import { useToast } from '@/hooks/use-toast';
import { useAuth } from '@/hooks/useAuth';
import { useWorkspace, type WorkspaceRole } from '@/hooks/useWorkspace';

const roles: { role: WorkspaceRole; label: string; permissions: string[] }[] = [
  { role: 'intern', label: 'Intern', permissions: ['View workspace dashboards and assigned projects', 'Update status of assigned tasks', 'Comment and log time', 'No project or role management'] },
  { role: 'employee', label: 'Employee', permissions: ['Create tasks', 'Update own / assigned tasks', 'Upload media', 'View own analytics'] },
  { role: 'project_lead', label: 'Project Lead', permissions: ['Coordinate tasks in projects you lead', 'Assign work to project members', 'Review and approve content', 'View project reports'] },
  { role: 'admin', label: 'Admin', permissions: ['Manage roles & permissions', 'Create / delete projects', 'Manage all tasks & members', 'Full analytics & reports'] },
  { role: 'manager', label: 'Manager', permissions: ['Create projects & tasks', 'Assign work to members', 'Approve content', 'View reports'] },
  { role: 'stakeholder', label: 'Stakeholder', permissions: ['Read-only project access', 'Comment & approve content', 'View reports'] },
];
const labelFor = (role: WorkspaceRole) => role === 'superadmin' ? 'Superadmin' : roles.find(item => item.role === role)?.label || role;

export const RoleManagement = () => {
  const { user } = useAuth();
  const { toast } = useToast();
  const { workspace, role, members, membersLoading, refreshMembers, updateMemberRole } = useWorkspace();
  const [busy, setBusy] = useState<string | null>(null);
  const canManage = role === 'superadmin' || role === 'admin';

  useEffect(() => { if (workspace) void refreshMembers(); }, [workspace?.id, refreshMembers]);

  const changeRole = async (memberId: string, nextRole: WorkspaceRole) => {
    setBusy(memberId);
    const result = await updateMemberRole(memberId, nextRole);
    setBusy(null);
    toast(result.error
      ? { title: 'Could not change role', description: result.error, variant: 'destructive' }
      : { title: 'Role updated', description: 'The member now has one current workspace role.' });
  };

  return <Card>
    <CardHeader>
      <CardTitle className="flex items-center gap-2"><Shield className="h-5 w-5" />Roles & Permissions</CardTitle>
      <CardDescription>Each member has one current role in this workspace. Project membership still controls which task details they can open.</CardDescription>
    </CardHeader>
    <CardContent className="space-y-7">
      <section className="space-y-3">
        <h3 className="font-medium">Current roles</h3>
        {membersLoading && <p className="text-sm text-muted-foreground">Loading members…</p>}
        {!membersLoading && members.length === 0 && <p className="text-sm text-muted-foreground">No workspace members yet.</p>}
        <div className="space-y-2">
          {members.map(member => <div key={member.id} className="flex flex-wrap items-center justify-between gap-3 rounded-lg border p-3">
            <div className="min-w-0"><p className="font-medium">{member.full_name || member.email}</p><p className="truncate text-xs text-muted-foreground">{member.email}</p></div>
            {canManage && member.user_id !== user?.id && member.role !== 'superadmin'
              ? <Select value={member.role} disabled={busy === member.id} onValueChange={value => void changeRole(member.id, value as WorkspaceRole)}>
                  <SelectTrigger className="w-40"><SelectValue /></SelectTrigger>
                  <SelectContent>{roles.map(item => <SelectItem key={item.role} value={item.role}>{item.label}</SelectItem>)}</SelectContent>
                </Select>
              : <Badge variant="secondary">{labelFor(member.role)}</Badge>}
          </div>)}
        </div>
      </section>
      <section className="space-y-3">
        <h3 className="font-medium">What each role can do</h3>
        <div className="grid gap-3 sm:grid-cols-2">
          {roles.map(item => <div key={item.role} className="rounded-xl border p-4"><Badge variant="secondary">{item.label}</Badge><ul className="mt-3 list-inside list-disc space-y-1 text-sm text-muted-foreground">{item.permissions.map(permission => <li key={permission}>{permission}</li>)}</ul></div>)}
        </div>
      </section>
    </CardContent>
  </Card>;
};
