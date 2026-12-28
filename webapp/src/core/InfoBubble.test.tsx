import { cleanup, render, screen } from '@testing-library/react';
import { afterEach, expect, test } from 'vitest';
import { InfoBubble } from './InfoBubble';

afterEach(cleanup);

test('the button names its subject and opens its own bubble', () => {
  render(
    <>
      <InfoBubble about="theme">Device follows this device.</InfoBubble>
      <InfoBubble about="risk">Nine or more needs a CRP.</InfoBubble>
    </>,
  );
  const button = screen.getByRole('button', { name: 'About theme' });
  const bubble = document.getElementById(button.getAttribute('popovertarget') ?? '');
  expect(bubble?.textContent).toBe('Device follows this device.');
  // An "auto" popover closes with Esc or a press outside.
  expect(bubble?.getAttribute('popover')).toBe('auto');
});
