import type { Account, Space } from './account';

const key = (userId: string) => `fms.space.${userId}`;

export function rememberSpace(userId: string, kind: Space['kind']): void {
  localStorage.setItem(key(userId), kind);
}

/** The space that was open last, or the organization for someone who is in one. */
export function lastSpace(userId: string): Space['kind'] {
  return localStorage.getItem(key(userId)) === 'personal' ? 'personal' : 'organization';
}

const inTeam = 'fms.inTeam';

/** Whether the switch between spaces was there last time, so its outline can keep its place. */
export function hadTeam(): boolean {
  return localStorage.getItem(inTeam) === 'yes';
}

export function rememberTeam(member: boolean): void {
  localStorage.setItem(inTeam, member ? 'yes' : 'no');
}

/** Falls back to the personal space for someone who is in no organization. */
export function spaceOf({ profile, organization }: Account, kind: Space['kind']): Space {
  return kind === 'organization' && organization
    ? { kind, id: organization.id, name: organization.name }
    : { kind: 'personal', id: profile.id, name: 'Personal' };
}

/** What the records of a space have in common, to look them up with `match`. */
export function recordsOf({ kind, id }: Space): Record<string, string> {
  return kind === 'organization' ? { organization_id: id } : { person_id: id };
}
