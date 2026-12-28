import { expect, test } from 'vitest';
import type { Space } from '../core/account';
import { standing } from './dashboard';

const team: Space = { kind: 'organization', id: 'o', name: 'Team' };
const own: Space = { kind: 'personal', id: 'p', name: 'Personal' };

test('a risky mission of an organization waits for a CRP', () => {
  expect(standing({ status: 'planning', risk: 8, approval: '' }, team)).toBe('Planned');
  expect(standing({ status: 'planning', risk: 9, approval: '' }, team)).toBe('Waiting for approval');
  expect(standing({ status: 'planning', risk: 9, approval: 'approved_offline' }, team)).toBe('Approved');
  expect(standing({ status: 'planning', risk: 9, approval: 'rejected' }, team)).toBe('Not approved');
});

test('nobody approves a personal mission', () => {
  expect(standing({ status: 'planning', risk: 25, approval: '' }, own)).toBe('Planned');
});

test('a mission that is being flown says so', () => {
  expect(standing({ status: 'in_progress', risk: 25, approval: 'approved' }, team)).toBe('In progress');
});
