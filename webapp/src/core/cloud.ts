import { createClient } from '@supabase/supabase-js';
import { sessionStore } from './sessionStore';

// The key is meant to be public. What someone can open is decided by the
// database, from the account they are signed in with.
const url = import.meta.env.VITE_CLOUD_URL ?? 'https://delknimidhqermqjlfja.supabase.co';
const key = import.meta.env.VITE_CLOUD_KEY ?? 'sb_publishable_ATMMxw1bEICrfw2MdFN6hw_DvLjc5V1';

export const cloud = createClient(url, key, {
  // Emails hold codes, not links, so the address never carries a session.
  auth: { storage: sessionStore, storageKey: 'fms.session', detectSessionInUrl: false },
});

/** The data of an answer, or its error thrown. */
export function take<T>({ data, error }: { data: T; error: unknown }): NonNullable<T> {
  if (error) throw error;
  return data as NonNullable<T>;
}
