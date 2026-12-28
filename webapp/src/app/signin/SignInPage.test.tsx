import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import * as signin from './signin';
import { SignInPage } from './SignInPage';

vi.mock('./signin');
const actions = vi.mocked(signin);

beforeEach(() => {
  vi.resetAllMocks();
  actions.signIn.mockResolvedValue('done');
  render(<SignInPage />);
});
afterEach(cleanup);

const type = (label: string, value: string) =>
  fireEvent.change(screen.getByLabelText(label), { target: { value } });
const press = (name: string) => fireEvent.click(screen.getByRole('button', { name }));
const fillIn = () => {
  type('Email', 'pilot@example.com');
  type('Password', 'correct horse');
};

test('signs in, and stays signed in unless told not to', async () => {
  fillIn();
  press('Sign in');
  await waitFor(() =>
    expect(actions.signIn).toHaveBeenCalledWith('pilot@example.com', 'correct horse', true),
  );
});

test('a wrong password keeps what was typed', async () => {
  actions.signIn.mockRejectedValue({ code: 'invalid_credentials' });
  fillIn();
  press('Sign in');
  expect((await screen.findByRole('alert')).textContent).toContain("don't match");
  expect(screen.getByLabelText<HTMLInputElement>('Email').value).toBe('pilot@example.com');
});

test('an email that was never confirmed asks for its code', async () => {
  actions.signIn.mockResolvedValue('confirm');
  fillIn();
  press('Sign in');
  type(await screen.findByLabelText('Code from the email').then(() => 'Code from the email'), '12 34-56');
  press('Confirm');
  await waitFor(() => expect(actions.confirmEmail).toHaveBeenCalledWith('pilot@example.com', '123456'));
});

test('a new account is confirmed with a code', async () => {
  press('Create an account');
  type('Email', 'new@example.com');
  type('New password', 'correct horse');
  press('Create account');
  await screen.findByLabelText('Code from the email');
  expect(actions.signUp).toHaveBeenCalledWith('new@example.com', 'correct horse');
  press('Send it again');
  await waitFor(() => expect(actions.sendConfirmCode).toHaveBeenCalledWith('new@example.com'));
});

test('a forgotten password: a used code is not asked for twice', async () => {
  type('Email', 'pilot@example.com');
  press('Forgot password?');
  press('Email me a code');
  await screen.findByLabelText('Code from the email');
  expect(actions.sendPasswordCode).toHaveBeenCalledWith('pilot@example.com');

  actions.setPassword.mockRejectedValueOnce({ code: 'weak_password' });
  type('Code from the email', '123456');
  type('New password', 'password');
  press('Set password');
  await screen.findByRole('alert');
  type('New password', 'correct horse');
  press('Set password');
  await waitFor(() => expect(actions.setPassword).toHaveBeenLastCalledWith('correct horse'));
  expect(actions.checkPasswordCode).toHaveBeenCalledTimes(1);
});
