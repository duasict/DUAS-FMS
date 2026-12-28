import { beforeEach, expect, test } from 'vitest';
import type { Account } from './account';
import { lastSpace, recordsOf, rememberSpace, spaceOf } from './spaces';

beforeEach(() => localStorage.clear());

const account = (organization: Account['organization']) =>
  ({ profile: { id: 'p1' }, organization }) as Account;
const team = { id: 'o1', name: 'Team', owner_id: 'p1', mission_prefix: 'UAS', primary_color: '#333AFF' };

test('a member starts in the organization, and their choice is remembered', () => {
  expect(spaceOf(account(team), lastSpace('p1'))).toMatchObject({ kind: 'organization', id: 'o1' });
  rememberSpace('p1', 'personal');
  expect(spaceOf(account(team), lastSpace('p1'))).toMatchObject({ kind: 'personal', id: 'p1' });
  expect(lastSpace('p2')).toBe('organization');
});

test('someone who was removed ends up in their personal space', () => {
  rememberSpace('p1', 'organization');
  expect(spaceOf(account(null), lastSpace('p1'))).toMatchObject({ kind: 'personal', id: 'p1' });
});

test('records are looked up by the side they belong to', () => {
  expect(recordsOf({ kind: 'organization', id: 'o1', name: 'Team' })).toEqual({ organization_id: 'o1' });
  expect(recordsOf({ kind: 'personal', id: 'p1', name: 'Personal' })).toEqual({ person_id: 'p1' });
});
