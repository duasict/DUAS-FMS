import type { Profile, Role } from '../../core/account';
import { cloud, take } from '../../core/cloud';
import type { HistoryEvent } from './rules';

export type Member = Pick<Profile, 'id' | 'name' | 'email' | 'phone' | 'unit' | 'role'>;

export interface JoinRequest {
  id: string;
  person_name: string;
  person_email: string;
}

export interface Team {
  members: Member[];
  requests: JoinRequest[];
  code: string;
  history: HistoryEvent[];
}

/** The members, and for a CRP also what only CRPs can see. */
export async function loadTeam(organizationId: string, isCrp: boolean, historyLength: number): Promise<Team> {
  const here = { organization_id: organizationId };
  const [members, requests, code, history] = await Promise.all([
    cloud.from('profiles').select('id,name,email,phone,unit,role').match(here).order('name').then(take),
    isCrp
      ? cloud
          .from('join_requests')
          .select('id,person_name,person_email')
          .match({ ...here, status: 'pending' })
          .order('created_at')
          .then(take)
      : [],
    isCrp ? cloud.from('join_codes').select('code').match(here).maybeSingle().then(take) : null,
    isCrp
      ? cloud
          .from('membership_history')
          .select('id,event,person_name,actor_name,old_role,new_role,created_at')
          .match(here)
          .order('id', { ascending: false })
          .limit(historyLength)
          .then(take)
      : [],
  ]);
  return { members, requests, code: code?.code ?? '', history };
}

/** The organization someone asked to join, while it has not answered. */
export async function loadMyRequest(userId: string): Promise<string | null> {
  const { data, error } = await cloud
    .from('join_requests')
    .select('organization_name')
    .match({ user_id: userId, status: 'pending' })
    .maybeSingle();
  if (error) throw error;
  return data?.organization_name ?? null;
}

async function call(name: string, values: Record<string, unknown> = {}) {
  const { data, error } = await cloud.rpc(name, values);
  if (error) throw error;
  return data;
}

type CodeAnswer = { status: 'found' | 'requested' | 'not_found' | 'blocked'; name?: string };

export const findOrganization = (code: string): Promise<CodeAnswer> =>
  call('find_organization', { join_code: code });
export const requestToJoin = (code: string): Promise<CodeAnswer> =>
  call('request_to_join', { join_code: code });
export const withdrawRequest = () => call('withdraw_join_request');
export const createOrganization = (name: string) => call('create_organization', { org_name: name });
export const newJoinCode = () => call('new_join_code');
export const decideRequest = (id: string, approve: boolean, role: Role) =>
  call('decide_join_request', { request_id: id, approve, new_role: role });
export const setRole = (id: string, role: Role) => call('set_member_role', { member_id: id, new_role: role });
export const transferOwnership = (id: string) => call('transfer_ownership', { member_id: id });
export const removeMember = (id: string) => call('remove_member', { member_id: id });
export const leaveOrganization = () => call('leave_organization');

export async function saveOrganization(
  id: string,
  changes: { name: string; mission_prefix: string; primary_color: string },
): Promise<void> {
  const { error } = await cloud.from('organizations').update(changes).eq('id', id);
  if (error) throw error;
}
