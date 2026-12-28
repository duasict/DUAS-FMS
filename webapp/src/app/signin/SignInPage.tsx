import { useState, type ReactNode } from 'react';
import { EaseHeight } from '../../core/EaseHeight';
import { CheckField, CodeField, Field, Form, NewPasswordField, Problem, useAction } from '../../core/Form';
import { Button } from '../../core/Page';
import {
  checkPasswordCode,
  confirmEmail,
  sendConfirmCode,
  sendPasswordCode,
  setPassword,
  signIn,
  signUp,
} from './signin';
import styles from './SignInPage.module.css';

type Step = 'sign-in' | 'sign-up' | 'confirm' | 'forgot' | 'reset';

/** Everything someone can do before they are signed in. */
export function SignInPage() {
  const [step, setStep] = useState<Step>('sign-in');
  const [email, setEmail] = useState('');
  const emailField = (
    <Field label="Email" type="email" autoComplete="username" required value={email} onChange={setEmail} />
  );
  const back = <Button onClick={() => setStep('sign-in')}>Back to sign in</Button>;

  return (
    <Card part={step}>
      {step === 'sign-in' && (
        <SignIn
          email={email}
          emailField={emailField}
          onConfirm={() => setStep('confirm')}
          onForgot={() => setStep('forgot')}
          onCreate={() => setStep('sign-up')}
        />
      )}
      {step === 'sign-up' && (
        <SignUp email={email} emailField={emailField} back={back} onDone={() => setStep('confirm')} />
      )}
      {step === 'confirm' && <Confirm email={email} back={back} />}
      {step === 'forgot' && (
        <>
          <h1>Forgot your password?</h1>
          <Form
            submit="Email me a code"
            busy="Sending"
            onSubmit={async () => {
              await sendPasswordCode(email);
              setStep('reset');
            }}
          >
            {emailField}
          </Form>
          <div className={styles.other}>{back}</div>
        </>
      )}
      {step === 'reset' && <Reset email={email} back={back} />}
    </Card>
  );
}

/** The logo over one card, for the pages before the app itself. */
export function Card({ part, children }: { part?: string; children: ReactNode }) {
  return (
    <main className={styles.page}>
      <div className={styles.brand}>
        <img src="./icon.png" alt="" width={44} height={44} />
        DUAS FMS
      </div>
      <div className={styles.card}>
        <EaseHeight part={part}>
          <div className={styles.part}>{children}</div>
        </EaseHeight>
      </div>
    </main>
  );
}

interface StepProps {
  email: string;
  emailField?: ReactNode;
  back?: ReactNode;
}

function SignIn(
  props: StepProps & { onConfirm: () => void; onForgot: () => void; onCreate: () => void },
) {
  const [password, setPasswordText] = useState('');
  const [stay, setStay] = useState(true);
  return (
    <>
      <h1>Sign in</h1>
      <Form
        submit="Sign in"
        busy="Signing in"
        onSubmit={async () => {
          if ((await signIn(props.email, password, stay)) === 'confirm') props.onConfirm();
        }}
      >
        {props.emailField}
        <Field
          label="Password"
          type="password"
          autoComplete="current-password"
          required
          value={password}
          onChange={setPasswordText}
        />
        <CheckField label="Stay signed in" checked={stay} onChange={setStay} />
      </Form>
      <div className={styles.other}>
        <Button onClick={props.onForgot}>Forgot password?</Button>
        <Button onClick={props.onCreate}>Create an account</Button>
      </div>
    </>
  );
}

function SignUp({ email, emailField, back, onDone }: StepProps & { onDone: () => void }) {
  const [password, setPasswordText] = useState('');
  return (
    <>
      <h1>Create an account</h1>
      <Form
        submit="Create account"
        busy="Creating"
        onSubmit={async () => {
          await signUp(email, password);
          onDone();
        }}
      >
        {emailField}
        <NewPasswordField value={password} onChange={setPasswordText} />
      </Form>
      <div className={styles.other}>{back}</div>
    </>
  );
}

function Confirm({ email, back }: StepProps) {
  const [code, setCode] = useState('');
  return (
    <>
      <h1>Confirm your email</h1>
      <p className={styles.email}>We sent a 6-digit code to {email}, unless it already has an account.</p>
      <Form submit="Confirm" busy="Confirming" onSubmit={() => confirmEmail(email, code)}>
        <CodeField value={code} onChange={setCode} />
      </Form>
      <SendAgain send={() => sendConfirmCode(email)} other={back} />
    </>
  );
}

function Reset({ email, back }: StepProps) {
  const [code, setCode] = useState('');
  const [password, setPasswordText] = useState('');
  // A code works once, so it is not sent again when only the password was refused.
  const [checked, setChecked] = useState(false);
  return (
    <>
      <h1>Set a new password</h1>
      <p className={styles.email}>If {email} has an account, a 6-digit code is on its way.</p>
      <Form
        submit="Set password"
        busy="Setting"
        onSubmit={async () => {
          if (!checked) await checkPasswordCode(email, code);
          setChecked(true);
          await setPassword(password);
        }}
      >
        {!checked && <CodeField value={code} onChange={setCode} />}
        <NewPasswordField value={password} onChange={setPasswordText} />
      </Form>
      {!checked && <SendAgain send={() => sendPasswordCode(email)} other={back} />}
    </>
  );
}

function SendAgain({ send, other }: { send: () => Promise<void>; other: ReactNode }) {
  const { working, problem, run } = useAction();
  const [sent, setSent] = useState(false);
  return (
    <>
      <Problem text={problem} />
      <div className={styles.other}>
        <Button
          disabled={working || sent}
          onClick={() =>
            run(async () => {
              await send();
              setSent(true);
            })
          }
        >
          {sent ? 'Sent again' : 'Send it again'}
        </Button>
        {other}
      </div>
    </>
  );
}
