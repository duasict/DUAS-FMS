import { cloud } from '../../core/cloud';
import { isOffline } from '../../core/errors';
import { staySignedIn } from '../../core/sessionStore';

function check({ error }: { error: unknown }): void {
  if (error) throw error;
}

/** Answers whether the email still has to be confirmed. */
export async function signIn(email: string, password: string, stay: boolean): Promise<'done' | 'confirm'> {
  staySignedIn(stay);
  const { error } = await cloud.auth.signInWithPassword({ email, password });
  if (error?.code === 'email_not_confirmed') {
    await sendConfirmCode(email);
    return 'confirm';
  }
  check({ error });
  return 'done';
}

export async function signUp(email: string, password: string): Promise<void> {
  staySignedIn(true);
  check(await cloud.auth.signUp({ email, password }));
}

export async function sendConfirmCode(email: string): Promise<void> {
  check(await cloud.auth.resend({ type: 'signup', email }));
}

/** Also signs in. */
export async function confirmEmail(email: string, code: string): Promise<void> {
  check(await cloud.auth.verifyOtp({ type: 'signup', email, token: code }));
}

/** Goes well for every email, so nobody can find out who has an account. */
export async function sendPasswordCode(email: string): Promise<void> {
  const { error } = await cloud.auth.resetPasswordForEmail(email);
  if (isOffline(error)) throw error;
}

export async function checkPasswordCode(email: string, code: string): Promise<void> {
  staySignedIn(true);
  check(await cloud.auth.verifyOtp({ type: 'recovery', email, token: code }));
}

/** Signs out the other devices too. */
export async function setPassword(password: string): Promise<void> {
  check(await cloud.auth.signOut({ scope: 'others' }));
  check(await cloud.auth.updateUser({ password }));
}

/** This device only. */
export async function signOut(): Promise<void> {
  check(await cloud.auth.signOut({ scope: 'local' }));
}

export async function changePassword(email: string, current: string, next: string): Promise<void> {
  check(await cloud.auth.signInWithPassword({ email, password: current }));
  await setPassword(next);
}

export async function sendEmailChangeCodes(newEmail: string): Promise<void> {
  check(await cloud.auth.updateUser({ email: newEmail }));
}

/** Answers whether the change is complete, or the other address has to confirm it too. */
export async function confirmEmailChange(email: string, code: string): Promise<boolean> {
  const { data, error } = await cloud.auth.verifyOtp({ type: 'email_change', email, token: code });
  check({ error });
  return data.session !== null;
}
