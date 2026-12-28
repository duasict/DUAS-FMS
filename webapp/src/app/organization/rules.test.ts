import { expect, test } from 'vitest';
import { canManage, describe, rolesToGive } from './rules';

const owner = { id: 'o', isCrp: true, isOwner: true };
const crp = { id: 'c', isCrp: true, isOwner: false };
const pilot = { id: 'p', isCrp: false, isOwner: false };

test('only the owner makes and changes CRPs', () => {
  expect(rolesToGive(true).map((r) => r.value)).toContain('crp');
  expect(rolesToGive(false).map((r) => r.value)).toEqual(['pic', 'vo', 'gcs', 'tech']);
  expect(canManage(owner, { id: 'c', role: 'crp' })).toBe(true);
  expect(canManage(crp, { id: 'o', role: 'crp' })).toBe(false);
  expect(canManage(crp, { id: 'p', role: 'pic' })).toBe(true);
});

test('nobody manages themselves, and members manage nobody', () => {
  expect(canManage(owner, { id: 'o', role: 'crp' })).toBe(false);
  expect(canManage(pilot, { id: 'x', role: 'vo' })).toBe(false);
});

test('the history reads as sentences', () => {
  const entry = { id: 1, person_name: 'Ana', actor_name: 'Ben', old_role: 'vo', new_role: 'pic', created_at: '' };
  expect(describe({ ...entry, event: 'role_changed' })).toBe(
    'Ben changed Ana from Visual Observer to Pilot in Command',
  );
  expect(describe({ ...entry, event: 'left', person_name: '' })).toBe('Someone left');
});
