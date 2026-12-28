import { useCallback, useState } from 'react';
import { useAccount } from '../../core/account';
import { EaseHeight } from '../../core/EaseHeight';
import { Field, Form, Problem, useAction } from '../../core/Form';
import { LoadedView } from '../../core/LoadedView';
import { Button, Page, Panel } from '../../core/Page';
import { useLoad } from '../../core/useLoad';
import {
  createOrganization,
  findOrganization,
  loadMyRequest,
  requestToJoin,
  withdrawRequest,
} from './organization';
import styles from './Organization.module.css';

export function NoOrganization() {
  const { profile, refresh } = useAccount();
  const request = useLoad(useCallback(() => loadMyRequest(profile.id), [profile.id]));
  const [name, setName] = useState('');

  return (
    <Page title="Organization">
      <LoadedView from={request} outline={[214, 214]}>
        {(waitingFor) => (
          <>
            <Panel
              title="Join an organization"
              info="A Chief Remote Pilot can give you the code. They still have to let you in, and your personal records stay yours."
            >
              <EaseHeight part={waitingFor ? 'waiting' : 'join'}>
                {waitingFor ? (
                  <Waiting name={waitingFor} onDone={request.reload} />
                ) : (
                  <Join onDone={request.reload} />
                )}
              </EaseHeight>
            </Panel>
            <Panel
              title="Create an organization"
              info="You become its owner and a Chief Remote Pilot. Creating one withdraws a request that is still waiting."
            >
              <Form
                submit="Create"
                busy="Creating"
                onSubmit={async () => {
                  await createOrganization(name);
                  await refresh();
                }}
              >
                <Field label="Name" required maxLength={80} value={name} onChange={setName} />
              </Form>
            </Panel>
          </>
        )}
      </LoadedView>
    </Page>
  );
}

const refusals: Record<string, string> = {
  not_found: 'No organization on this frequency! Check the code with whoever gave it to you.',
  blocked: 'Too many wrong codes, so you are in a holding pattern! Try again in 15 minutes.',
};

function Join({ onDone }: { onDone: () => Promise<void> }) {
  const [code, setCode] = useState('');
  const [found, setFound] = useState('');
  const [refusal, setRefusal] = useState('');
  const type = (text: string) => {
    const plain = text.toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 8);
    setCode(plain.length > 4 ? `${plain.slice(0, 4)}-${plain.slice(4)}` : plain);
    setRefusal('');
  };

  return (
    <EaseHeight part={found ? 'found' : 'code'}>
      {found ? (
        <Form
          submit="Ask to join"
          busy="Asking"
          onSubmit={async () => {
            const { status } = await requestToJoin(code);
            if (status === 'requested') return onDone();
            setRefusal(refusals[status] ?? '');
            setFound('');
          }}
          more={<Button onClick={() => setFound('')}>Back</Button>}
        >
          <p>
            This code belongs to <strong className={styles.name}>{found}</strong>
          </p>
        </Form>
      ) : (
        <Form
          submit="Find"
          busy="Finding"
          onSubmit={async () => {
            setRefusal('');
            const { status, name = '' } = await findOrganization(code);
            if (status === 'found') setFound(name);
            else setRefusal(refusals[status] ?? '');
          }}
        >
          <Field
            label="Join code"
            placeholder="ABCD-1234"
            autoComplete="off"
            pattern="[A-Z]{4}-[0-9]{4}"
            title="4 letters and 4 digits"
            required
            value={code}
            onChange={type}
          />
          <Problem text={refusal} />
        </Form>
      )}
    </EaseHeight>
  );
}

function Waiting({ name, onDone }: { name: string; onDone: () => Promise<void> }) {
  const { working, problem, run } = useAction();
  return (
    <div className={styles.stack}>
      <p>
        <strong className={styles.name}>{name}</strong> has your request, so a Chief Remote Pilot can let you in.
      </p>
      <Problem text={problem} />
      <div>
        <Button
          disabled={working}
          onClick={() =>
            run(async () => {
              await withdrawRequest();
              await onDone();
            })
          }
        >
          {working ? 'Withdrawing' : 'Withdraw'}
        </Button>
      </div>
    </div>
  );
}
