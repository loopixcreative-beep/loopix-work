import { supabase } from '@/integrations/supabase/client';

/** Null means the workspace superadmin can access every project. */
export async function accessibleProjectIds(userId: string | undefined, role: string | null) {
  if (role === 'superadmin') return null;
  if (!userId) return new Set<string>();
  const { data, error } = await (supabase as any)
    .from('project_memberships').select('project_id').eq('user_id', userId);
  if (error) throw error;
  return new Set<string>((data ?? []).map((row: { project_id: string }) => row.project_id));
}
