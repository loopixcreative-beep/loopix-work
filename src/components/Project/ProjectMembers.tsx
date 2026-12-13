import { useCallback, useEffect, useState } from 'react';
import { supabase } from '@/integrations/supabase/client';
import { useWorkspace } from '@/hooks/useWorkspace';
import { useToast } from '@/hooks/use-toast';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import { Badge } from '@/components/ui/badge';
import { PresenceAvatar } from '@/components/ui/presence-avatar';
import { Users } from 'lucide-react';

const ProjectMembers = ({ projectId, leadId }: { projectId: string; leadId?: string }) => {
  const { role, members: workspaceMembers, refreshMembers } = useWorkspace();
  const { toast } = useToast();
  const [userIds, setUserIds] = useState<string[]>([]);
  const [loading, setLoading] = useState(true);
  const [busy, setBusy] = useState<string | null>(null);
  const canManage = role === 'superadmin' || role === 'admin';

  const load = useCallback(async () => {
    setLoading(true);
    const { data, error } = await (supabase as any).from('project_memberships').select('user_id').eq('project_id', projectId);
    if (error) toast({ title: 'Could not load project team', description: error.message, variant: 'destructive' });
    else setUserIds((data ?? []).map((row: { user_id: string }) => row.user_id));
    setLoading(false);
  }, [projectId, toast]);

  useEffect(() => { void load(); }, [load]);
  useEffect(() => { if (canManage) void refreshMembers(); }, [canManage, refreshMembers]);

  const change = async (userId: string, add: boolean) => {
    setBusy(userId);
    const query = (supabase as any).from('project_memberships');
    const { error } = add
      ? await query.insert({ project_id: projectId, user_id: userId })
      : await query.delete().eq('project_id', projectId).eq('user_id', userId);
    if (error) toast({ title: 'Could not update project access', description: error.message, variant: 'destructive' });
    else { toast({ title: add ? 'Member added to project' : 'Member removed from project' }); await load(); }
    setBusy(null);
  };

  const included = workspaceMembers.filter(member => userIds.includes(member.user_id));
  const available = workspaceMembers.filter(member => !userIds.includes(member.user_id));

  return <Card>
    <CardHeader><CardTitle className="flex items-center gap-2"><Users className="h-5 w-5" />Project team <Badge variant="secondary">{userIds.length}</Badge></CardTitle></CardHeader>
    <CardContent className="space-y-5">
      {loading ? <p className="text-sm text-muted-foreground">Loading team…</p> : <>
        {included.length === 0 && <p className="text-sm text-muted-foreground">No team members have been added to this project.</p>}
        {included.map(member => <div key={member.user_id} className="flex items-center gap-3 rounded-lg border p-3">
          <PresenceAvatar userId={member.user_id} size="md" name={member.full_name} email={member.email} avatarUrl={member.avatar_url} />
          <div className="min-w-0 flex-1"><p className="truncate font-medium">{member.full_name || member.email}</p><p className="truncate text-xs text-muted-foreground">{member.email}</p></div>
          {member.user_id === leadId && <Badge>Lead</Badge>}
          {canManage && <Button variant="outline" size="sm" disabled={busy === member.user_id} onClick={() => void change(member.user_id, false)}>Remove</Button>}
        </div>)}
        {canManage && <div className="space-y-2 border-t pt-4">
          <h3 className="font-medium">Add a workspace member</h3>
          {available.length === 0 ? <p className="text-sm text-muted-foreground">Everyone in this workspace is already on this project.</p> : available.map(member => <div key={member.user_id} className="flex items-center gap-3 rounded-lg border p-3">
            <div className="min-w-0 flex-1"><p className="truncate font-medium">{member.full_name || member.email}</p><p className="truncate text-xs text-muted-foreground">{member.email}</p></div>
            <Button size="sm" disabled={busy === member.user_id} onClick={() => void change(member.user_id, true)}>Add</Button>
          </div>)}
        </div>}
      </>}
    </CardContent>
  </Card>;
};

export default ProjectMembers;
