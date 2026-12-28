import { createContext, useContext } from 'react';
import { cloud, take } from './cloud';
import { options } from './shared';

export type Role = 'crp' | 'pic' | 'vo' | 'gcs' | 'tech';

export interface Profile {
  id: string;
  name: string;
  email: string;
  phone: string;
  unit: string;
  role: Role;
  organization_id: string | null;
  license_number: string;
  license_expiry_date: string | null;
  license_verified: boolean;
}

export interface Organization {
  id: string;
  name: string;
  owner_id: string;
  mission_prefix: string;
  primary_color: string;
}

/** Where records belong: to the person, or to their organization. */
export interface Space {
  kind: 'personal' | 'organization';
  id: string;
  name: string;
}

export interface Account {
  profile: Profile;
  organization: Organization | null;
}

export interface AccountContext extends Account {
  isCrp: boolean;
  isOwner: boolean;
  space: Space;
  openSpace: (kind: Space['kind']) => void;
  refresh: () => Promise<void>;
}

export const AccountContext = createContext<AccountContext | null>(null);

/** The signed-in person, their organization and the space that is open. */
export function useAccount(): AccountContext {
  const account = useContext(AccountContext);
  if (!account) throw new Error('Nobody is signed in here');
  return account;
}

export async function loadAccount(userId: string): Promise<Account> {
  const profile: Profile = take(
    await cloud
      .from('profiles')
      .select(
        'id,name,email,phone,unit,role,organization_id,license_number,license_expiry_date,license_verified',
      )
      .eq('id', userId)
      .single(),
  );
  if (!profile.organization_id) return { profile, organization: null };
  const organization: Organization = take(
    await cloud
      .from('organizations')
      .select('id,name,owner_id,mission_prefix,primary_color')
      .eq('id', profile.organization_id)
      .single(),
  );
  return { profile, organization };
}

export async function saveProfile(
  id: string,
  changes: Partial<Pick<Profile, 'name' | 'phone' | 'unit'>>,
): Promise<void> {
  const { error } = await cloud.from('profiles').update(changes).eq('id', id);
  if (error) throw error;
}

export const roleName = (role: string | null): string =>
  options.memberRoles.find(({ value }) => value === role)?.label ?? '';
