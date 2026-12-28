const messages: Record<string, string> = {
  invalid_credentials: "That email and password don't match! Check for a typo, or set a new password.",
  user_already_exists: 'That email already has an account! Sign in instead.',
  email_exists: 'That email already has an account! Pick another one.',
  weak_password: "That password won't pass preflight! Pick a longer or less common one.",
  same_password: "That's your old password in a new hat! Pick a different one.",
  otp_expired: "That code isn't cleared for takeoff! Check the digits, or ask for a new one.",
  over_email_send_rate_limit: 'Easy on the throttle! Wait a minute, then ask for a new code.',
  over_request_rate_limit: 'Easy on the throttle! Wait a minute, then try again.',
  email_address_invalid: 'That email looks off course! Check the spelling.',
  validation_failed: 'Something looks off course! Check what you typed.',
  email_address_not_authorized:
    "Our mail can't reach that address yet! Ask whoever runs this project to set up email.",
  signup_disabled: 'New accounts are grounded for now! Ask whoever runs this project.',
};

const field = (error: unknown, name: string): string => {
  const value = (error as Record<string, unknown> | null)?.[name];
  return typeof value === 'string' ? value : '';
};

/** Whether the cloud could not be reached at all. */
export function isOffline(error: unknown): boolean {
  return /failed to fetch|networkerror|load failed|fetch failed/i.test(field(error, 'message'));
}

/** What to tell the person about an error. */
export function friendly(error: unknown): string {
  if (isOffline(error)) return 'No signal up here! Check your connection and try again.';
  const code = field(error, 'code');
  const known = messages[code];
  if (known) return known;
  // The database explains its own refusals, unlike a plain missing permission.
  const message = field(error, 'message');
  if (/^(42501|23514|23505)$/.test(code) && !/permission denied|violates/i.test(message)) {
    return `Hold short! ${message}.`;
  }
  return 'We hit some turbulence! Give it another go.';
}
