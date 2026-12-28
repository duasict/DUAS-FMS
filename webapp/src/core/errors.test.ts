import { expect, test } from 'vitest';
import { friendly, isOffline } from './errors';

test('a known problem says what to do next', () => {
  expect(friendly({ code: 'invalid_credentials' })).toContain('set a new password');
});

test('no connection is told apart from a refusal', () => {
  expect(isOffline(new TypeError('Failed to fetch'))).toBe(true);
  expect(isOffline({ message: 'TypeError: Failed to fetch', code: '' })).toBe(true);
  expect(isOffline({ code: 'invalid_credentials', message: 'Invalid login credentials' })).toBe(false);
});

test("the database's own reasons are passed on", () => {
  expect(friendly({ code: '42501', message: 'Transfer ownership before leaving' })).toBe(
    'Hold short! Transfer ownership before leaving.',
  );
});

test('raw messages are never shown', () => {
  for (const error of [
    { code: '42501', message: 'permission denied for table profiles' },
    { code: '23514', message: 'new row violates check constraint "x"' },
    new Error('Cannot read properties of undefined'),
    null,
  ]) {
    expect(friendly(error)).toBe('We hit some turbulence! Give it another go.');
  }
});
