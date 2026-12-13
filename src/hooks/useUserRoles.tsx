import { useWorkspace, type WorkspaceRole } from './useWorkspace';

export type AppRole = WorkspaceRole;

/** Legacy callers now read the single current workspace role. */
export const useUserRoles = () => {
  const { role, loading } = useWorkspace();
  const isAdmin = role === 'admin' || role === 'superadmin';
  const isManager = role === 'manager';
  return { roles: role ? [role] : [], isAdmin, isManager, canManageAll: isAdmin || isManager, loading };
};
