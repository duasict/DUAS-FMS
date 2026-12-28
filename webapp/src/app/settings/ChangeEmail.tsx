import { useState } from 'react';
import { EaseHeight } from '../../core/EaseHeight';
import { CodeField, Field, Form } from '../../core/Form';
import { confirmEmailChange, sendEmailChangeCodes } from '../signin/signin';

/** The new address confirms first, and then the old one if the cloud asks for it. */
export function ChangeEmail({ email, onDone }: { email: string; onDone: () => Promise<void> }) {
  const [newEmail, setNewEmail] = useState('');
  const [asking, setAsking] = useState<string | null>(null);
  const [code, setCode] = useState('');

  return (
    <EaseHeight part={asking ?? 'address'}>
      {asking === null ? (
        <Form
          submit="Email me a code"
          busy="Sending"
          onSubmit={async () => {
            await sendEmailChangeCodes(newEmail);
            setAsking(newEmail);
          }}
        >
          <Field
            label="New email"
            type="email"
            autoComplete="email"
            required
            value={newEmail}
            onChange={setNewEmail}
          />
        </Form>
      ) : (
        <Form
          submit="Confirm"
          busy="Confirming"
          onSubmit={async () => {
            if (await confirmEmailChange(asking, code)) return onDone();
            setCode('');
            setAsking(email);
          }}
        >
          <CodeField label={`Code sent to ${asking}`} value={code} onChange={setCode} />
        </Form>
      )}
    </EaseHeight>
  );
}
