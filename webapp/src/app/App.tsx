import { useCallback, useEffect, useMemo, useState } from 'react';
import { HashRouter } from 'react-router';
import { AccountContext, loadAccount, saveProfile, type Account, type Space } from '../core/account';
import { friendly } from '../core/errors';
import { Field, Form } from '../core/Form';
import { Button } from '../core/Page';
import { lastSpace, rememberSpace, rememberTeam, spaceOf } from '../core/spaces';
import { useLoad } from '../core/useLoad';
import { Shell, ShellSkeleton } from './Shell';
import { signOut } from './signin/signin';
import { Card, SignInPage } from './signin/SignInPage';
import { useSession } from './useSession';

export function App() {
  const { userId, settingPassword } = useSession();
  if (userId === undefined) return <ShellSkeleton />;
  if (userId === null || settingPassword) return <SignInPage />;
  return <SignedIn key={userId} userId={userId} />;
}

function SignedIn({ userId }: { userId: string }) {
  const load = useCallback(() => loadAccount(userId), [userId]);
  const { data: account, error, reload } = useLoad(load);

  // Someone may have been let in, removed or given another role meanwhile.
  useEffect(() => {
    const look = () => {
      if (document.visibilityState === 'visible') void reload();
    };
    document.addEventListener('visibilitychange', look);
    return () => document.removeEventListener('visibilitychange', look);
  }, [reload]);

  if (!account) {
    if (!error) return <ShellSkeleton />;
    return (
      <Card>
        <p role="alert">{friendly(error)}</p>
        <Button primary onClick={reload}>
          Try again
        </Button>
        <Button onClick={signOut}>Sign out</Button>
      </Card>
    );
  }
  if (!account.profile.name) return <FirstName account={account} onSaved={reload} />;
  return <Opened account={account} refresh={reload} />;
}

/** Asked once, because other members only know someone by their name. */
function FirstName({ account, onSaved }: { account: Account; onSaved: () => Promise<void> }) {
  const [name, setName] = useState('');
  return (
    <Card>
      <h1>What is your name?</h1>
      <Form
        submit="Continue"
        busy="Saving"
        onSubmit={async () => {
          await saveProfile(account.profile.id, { name: name.trim() });
          await onSaved();
        }}
      >
        <Field
          label="Full name"
          info="Shown on flight records, and to the members of your organization."
          autoComplete="name"
          pattern=".*\S.*"
          title="Your name"
          required
          value={name}
          onChange={setName}
        />
      </Form>
    </Card>
  );
}

function Opened({ account, refresh }: { account: Account; refresh: () => Promise<void> }) {
  const { profile, organization } = account;
  const [kind, setKind] = useState(() => lastSpace(profile.id));
  const member = organization !== null;
  useEffect(() => rememberTeam(member), [member]);
  const value = useMemo(
    () => ({
      ...account,
      isCrp: organization !== null && profile.role === 'crp',
      isOwner: organization?.owner_id === profile.id,
      space: spaceOf(account, kind),
      openSpace: (next: Space['kind']) => {
        rememberSpace(profile.id, next);
        setKind(next);
      },
      refresh,
    }),
    [account, organization, profile, kind, refresh],
  );
  // The page is kept after the # in the address, which works on any static host.
  return (
    <AccountContext value={value}>
      <HashRouter>
        <Shell />
      </HashRouter>
    </AccountContext>
  );
}
