import { useEffect, useState } from 'react';
import { cloud } from '../core/cloud';

interface Session {
  /** Undefined until it is known whether someone is signed in. */
  userId?: string | null;
  /** Signed in with a code, but the new password is not set yet. */
  settingPassword: boolean;
}

export function useSession(): Session {
  const [session, setSession] = useState<Session>({ settingPassword: false });
  useEffect(() => {
    const { data } = cloud.auth.onAuthStateChange((event, now) => {
      setSession((before) => ({
        userId: now?.user.id ?? null,
        settingPassword:
          event === 'PASSWORD_RECOVERY' ||
          (before.settingPassword && now !== null && event !== 'USER_UPDATED'),
      }));
    });
    return () => data.subscription.unsubscribe();
  }, []);
  return session;
}
