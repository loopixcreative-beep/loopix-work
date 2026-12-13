import { useWorkspace } from './useWorkspace';

export const useAdminCheck = () => {
  const { role, loading } = useWorkspace();
  return { isAdmin: role === 'admin' || role === 'superadmin', loading };
};
