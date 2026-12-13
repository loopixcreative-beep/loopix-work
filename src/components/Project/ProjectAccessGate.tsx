import { useEffect, useState } from 'react';
import { Link, useParams } from 'react-router-dom';
import { LockKeyhole } from 'lucide-react';
import { supabase } from '@/integrations/supabase/client';
import { Button } from '@/components/ui/button';
import { Card, CardContent } from '@/components/ui/card';
import { useAuth } from '@/hooks/useAuth';

export function ProjectAccessGate({ children }: { children: React.ReactNode }) {
  const { projectId, issueId } = useParams();
  const { user } = useAuth();
  const [allowed, setAllowed] = useState<boolean | null>(null);

  useEffect(() => {
    if ((!projectId && !issueId) || !user) return;
    let active = true;
    const check = async () => {
      const targetId = projectId || (await supabase.from('issues').select('project_id').eq('id', issueId).maybeSingle()).data?.project_id;
      if (!targetId) { if (active) setAllowed(false); return; }
      const { data, error } = await (supabase as any).rpc('can_access_project', { _project_id: targetId });
      if (active) setAllowed(!error && data === true);
    };
    setAllowed(null);
    void check();
    const refreshOnFocus = () => { if (document.visibilityState === 'visible') void check(); };
    document.addEventListener('visibilitychange', refreshOnFocus);
    const timer = window.setInterval(check, 15000);
    return () => {
      active = false;
      document.removeEventListener('visibilitychange', refreshOnFocus);
      window.clearInterval(timer);
    };
  }, [projectId, issueId, user]);

  if (allowed === null) return <div className="p-8 text-center text-muted-foreground">Checking project access…</div>;
  if (!allowed) return (
    <Card className="mx-auto mt-12 max-w-lg text-center">
      <CardContent className="space-y-4 p-8">
        <LockKeyhole className="mx-auto h-10 w-10 text-muted-foreground" />
        <h1 className="text-xl font-semibold">Project access unavailable</h1>
        <p className="text-muted-foreground">You can see this item in the workspace, but you are not currently included in its project. Please ask your workspace lead for access if you need to open it.</p>
        <Button asChild><Link to="/app/projects">Back to projects</Link></Button>
      </CardContent>
    </Card>
  );
  return <>{children}</>;
}
