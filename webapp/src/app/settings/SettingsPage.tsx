import { useState } from 'react';
import { roleName, saveProfile, useAccount } from '../../core/account';
import { Choices } from '../../core/Choices';
import { Dialog, useDialog } from '../../core/Dialog';
import { Field, Form, NewPasswordField, Problem, useAction } from '../../core/Form';
import { Button, Page, Panel } from '../../core/Page';
import { applyTheme, savedTheme, type Theme } from '../../core/theme';
import { changePassword, signOut } from '../signin/signin';
import { ChangeEmail } from './ChangeEmail';
import styles from './SettingsPage.module.css';

const themes: { value: Theme; label: string }[] = [
  { value: 'system', label: 'Device' },
  { value: 'light', label: 'Light' },
  { value: 'dark', label: 'Dark' },
];

export function SettingsPage() {
  const [theme, setTheme] = useState(savedTheme);
  return (
    <Page title="Settings">
      <Details />
      <SignInDetails />
      <Panel title="Theme" info="Device matches the light or dark setting of this device.">
        <Choices
          label="Theme"
          hideLabel
          items={themes}
          value={theme}
          onChange={(value) => {
            applyTheme(value);
            setTheme(value);
          }}
        />
      </Panel>
    </Page>
  );
}

function Details() {
  const { profile, refresh } = useAccount();
  const [name, setName] = useState(profile.name);
  const [phone, setPhone] = useState(profile.phone);
  const [unit, setUnit] = useState(profile.unit);
  const next = { name: name.trim(), phone: phone.trim(), unit: unit.trim() };
  const same = next.name === profile.name && next.phone === profile.phone && next.unit === profile.unit;
  return (
    <Panel title="About you">
      <Form
        submit="Save"
        busy="Saving"
        idle={same}
        onSubmit={async () => {
          await saveProfile(profile.id, next);
          await refresh();
        }}
      >
        <div className={styles.fields}>
          <Field
            label="Full name"
            autoComplete="name"
            pattern=".*\S.*"
            title="Your name"
            required
            value={name}
            onChange={setName}
          />
          <Field label="Phone" type="tel" autoComplete="tel" value={phone} onChange={setPhone} />
          <Field label="Unit" autoComplete="organization" value={unit} onChange={setUnit} />
        </div>
      </Form>
    </Panel>
  );
}

function SignInDetails() {
  const { profile, organization, refresh } = useAccount();
  const dialog = useDialog<'email' | 'password'>();
  const { working, problem, run } = useAction();
  const finish = async () => {
    dialog.close();
    await refresh();
  };
  return (
    <Panel
      title="Account"
      info="Keep the email up to date, because a forgotten password is replaced with a code sent there."
    >
      <div className={styles.stack}>
        <dl className={styles.facts}>
          <div>
            <dt>Email</dt>
            <dd>{profile.email}</dd>
          </div>
          {organization && (
            <div>
              <dt>Role</dt>
              <dd>{roleName(profile.role)}</dd>
            </div>
          )}
          <div>
            <dt>License</dt>
            <dd>
              {profile.license_verified ? profile.license_number : 'Scan it with the phone app to add it'}
            </dd>
          </div>
        </dl>
        <div className={styles.actions}>
          <Button onClick={() => dialog.show('email')}>Change email</Button>
          <Button onClick={() => dialog.show('password')}>Change password</Button>
          <Button disabled={working} onClick={() =>
            run(async () => {
              await signOut();
              // Whoever signs in next starts at home.
              window.location.hash = '/';
            })
          }>
            {working ? 'Signing out' : 'Sign out'}
          </Button>
        </div>
        <Problem text={problem} />
      </div>
      <Dialog
        open={dialog.open}
        title={dialog.about === 'email' ? 'Change email' : 'Change password'}
        onClose={dialog.close}
      >
        {dialog.about === 'email' && <ChangeEmail key={dialog.turn} email={profile.email} onDone={finish} />}
        {dialog.about === 'password' && (
          <ChangePassword key={dialog.turn} email={profile.email} onDone={finish} />
        )}
      </Dialog>
    </Panel>
  );
}

function ChangePassword({ email, onDone }: { email: string; onDone: () => Promise<void> }) {
  const [current, setCurrent] = useState('');
  const [next, setNext] = useState('');
  return (
    <Form
      submit="Change password"
      busy="Changing"
      onSubmit={async () => {
        await changePassword(email, current, next);
        await onDone();
      }}
    >
      <Field
        label="Current password"
        info="Changing it signs you out on your other devices."
        type="password"
        autoComplete="current-password"
        required
        value={current}
        onChange={setCurrent}
      />
      <NewPasswordField value={next} onChange={setNext} />
    </Form>
  );
}
