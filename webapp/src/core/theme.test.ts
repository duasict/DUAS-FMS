import { beforeEach, expect, test } from 'vitest';
import { applyTheme, savedTheme } from './theme';

beforeEach(() => {
  localStorage.clear();
  delete document.documentElement.dataset.theme;
});

test('follows the device until a theme is chosen', () => {
  expect(savedTheme()).toBe('system');
});

test('a chosen theme is remembered', () => {
  applyTheme('dark');
  expect(document.documentElement.dataset.theme).toBe('dark');
  expect(savedTheme()).toBe('dark');
  applyTheme('system');
  expect(document.documentElement.dataset.theme).toBeUndefined();
  expect(savedTheme()).toBe('system');
});

test('a damaged setting falls back to the device', () => {
  localStorage.setItem('fms.theme', 'purple');
  expect(savedTheme()).toBe('system');
});
