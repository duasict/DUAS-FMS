import { Eye, EyeOff } from 'lucide-react';
import { useId, useState, type InputHTMLAttributes, type ReactNode } from 'react';
import controls from './controls.module.css';
import { EaseHeight } from './EaseHeight';
import { friendly } from './errors';
import styles from './Form.module.css';
import { InfoBubble } from './InfoBubble';
import { Button } from './Page';

interface FormProps {
  /** What the button does, and what it says meanwhile. */
  submit: string;
  busy: string;
  onSubmit: () => Promise<unknown>;
  children?: ReactNode;
  /** Nothing to do yet, such as nothing changed. */
  idle?: boolean;
  /** More buttons beside the first. */
  more?: ReactNode;
}

/** Fields with one button. A failure shows under them, and nothing typed is lost. */
export function Form({ submit, busy, onSubmit, children, idle = false, more }: FormProps) {
  const { working, problem, run } = useAction();
  return (
    <form
      className={styles.form}
      onSubmit={(event) => {
        event.preventDefault();
        void run(onSubmit);
      }}
    >
      {children}
      <Problem text={problem} />
      <div className={styles.actions}>
        <Button type="submit" primary disabled={working || idle}>
          {working ? busy : submit}
        </Button>
        {more}
      </div>
    </form>
  );
}

/** Runs one thing at a time, and keeps what went wrong for the person to read. */
export function useAction() {
  const [working, setWorking] = useState(false);
  const [problem, setProblem] = useState('');
  const run = async (action: () => Promise<unknown>) => {
    if (working) return;
    setWorking(true);
    setProblem('');
    try {
      await action();
    } catch (error) {
      setProblem(friendly(error));
    }
    setWorking(false);
  };
  return { working, problem, run };
}

/** Takes no room while there is no problem. Belongs in a flex column with the usual gap. */
export function Problem({ text }: { text: string }) {
  return (
    <div className={styles.problem}>
      <EaseHeight>
        {text && (
          <p role="alert" className={styles.error}>
            {text}
          </p>
        )}
      </EaseHeight>
    </div>
  );
}

interface FieldProps extends Omit<InputHTMLAttributes<HTMLInputElement>, 'onChange' | 'value'> {
  label: string;
  value: string;
  onChange: (value: string) => void;
  info?: ReactNode;
}

export function Field({ label, info, onChange, type, ...input }: FieldProps) {
  const id = useId();
  const [shown, setShown] = useState(false);
  const Icon = shown ? EyeOff : Eye;
  return (
    <div className={styles.field}>
      <div className={styles.label}>
        <label htmlFor={id}>{label}</label>
        {info && <InfoBubble about={label.toLowerCase()}>{info}</InfoBubble>}
      </div>
      <div className={styles.box}>
        <input
          {...input}
          id={id}
          type={shown ? 'text' : type}
          className={styles.input}
          onChange={(event) => onChange(event.target.value)}
        />
        {type === 'password' && (
          <button
            type="button"
            className={`${controls.control} ${styles.eye}`}
            aria-label={shown ? 'Hide password' : 'Show password'}
            onClick={() => setShown(!shown)}
          >
            <Icon aria-hidden size={20} />
          </button>
        )}
      </div>
    </div>
  );
}

/** The 6 digits from an email. */
export function CodeField(props: { value: string; onChange: (value: string) => void; label?: string }) {
  return (
    <Field
      label={props.label ?? 'Code from the email'}
      info="It can take a minute to arrive. Check the spam folder too."
      value={props.value}
      onChange={(value) => props.onChange(value.replace(/\D/g, '').slice(0, 6))}
      inputMode="numeric"
      autoComplete="one-time-code"
      pattern="[0-9]{6}"
      title="6 digits"
      required
    />
  );
}

/** A password that is about to be set. */
export function NewPasswordField(props: { value: string; onChange: (value: string) => void }) {
  return (
    <Field
      {...props}
      label="New password"
      info="At least 8 characters."
      type="password"
      autoComplete="new-password"
      minLength={8}
      required
    />
  );
}

export function CheckField(props: { label: string; checked: boolean; onChange: (on: boolean) => void }) {
  return (
    <label className={styles.check}>
      <input
        type="checkbox"
        checked={props.checked}
        onChange={(event) => props.onChange(event.target.checked)}
      />
      {props.label}
    </label>
  );
}
