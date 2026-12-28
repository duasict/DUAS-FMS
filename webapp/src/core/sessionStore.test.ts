import { beforeEach, expect, test } from 'vitest';
import { sessionStore, staySignedIn } from './sessionStore';

beforeEach(() => {
  localStorage.clear();
  sessionStorage.clear();
});

test('a session is kept in the browser by default', () => {
  sessionStore.setItem('s', 'one');
  expect(localStorage.getItem('s')).toBe('one');
  expect(sessionStore.getItem('s')).toBe('one');
});

test('a brief session stays in this tab only', () => {
  sessionStore.setItem('s', 'one');
  staySignedIn(false);
  sessionStore.setItem('s', 'two');
  expect(localStorage.getItem('s')).toBeNull();
  expect(sessionStore.getItem('s')).toBe('two');
});

test('signing out leaves nothing behind', () => {
  staySignedIn(false);
  sessionStore.setItem('s', 'one');
  staySignedIn(true);
  sessionStore.setItem('s', 'two');
  sessionStore.removeItem('s');
  expect(sessionStore.getItem('s')).toBeNull();
  expect(sessionStorage.getItem('s')).toBeNull();
});
