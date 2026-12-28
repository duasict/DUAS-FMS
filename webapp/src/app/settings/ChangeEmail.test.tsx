import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import * as signin from '../signin/signin';
import { ChangeEmail } from './ChangeEmail';

vi.mock('../signin/signin');
const actions = vi.mocked(signin);
const onDone = vi.fn(async () => {});

beforeEach(() => {
  vi.resetAllMocks();
  render(<ChangeEmail email="old@example.com" onDone={onDone} />);
});
afterEach(cleanup);

const type = (label: string, value: string) =>
  fireEvent.change(screen.getByLabelText(label), { target: { value } });
const press = (name: string) => fireEvent.click(screen.getByRole('button', { name }));

async function reachCode() {
  type('New email', 'new@example.com');
  press('Email me a code');
  await screen.findByLabelText('Code sent to new@example.com');
  type('Code sent to new@example.com', '111111');
  press('Confirm');
}

test('both addresses confirm the change', async () => {
  actions.confirmEmailChange.mockResolvedValueOnce(false).mockResolvedValueOnce(true);
  await reachCode();
  await screen.findByLabelText('Code sent to old@example.com');
  expect(onDone).not.toHaveBeenCalled();
  type('Code sent to old@example.com', '222222');
  press('Confirm');
  await waitFor(() => expect(onDone).toHaveBeenCalled());
  expect(actions.confirmEmailChange.mock.calls).toEqual([
    ['new@example.com', '111111'],
    ['old@example.com', '222222'],
  ]);
});

test('one code is enough when the cloud only asks for one', async () => {
  actions.confirmEmailChange.mockResolvedValue(true);
  await reachCode();
  await waitFor(() => expect(onDone).toHaveBeenCalled());
  expect(screen.queryByLabelText('Code sent to old@example.com')).toBeNull();
});
