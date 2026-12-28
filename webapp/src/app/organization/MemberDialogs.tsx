import { useState } from 'react';
import { useAccount, type Role } from '../../core/account';
import { Choices } from '../../core/Choices';
import { EaseHeight } from '../../core/EaseHeight';
import { Form, Problem, useAction } from '../../core/Form';
import { Button } from '../../core/Page';
import {
  decideRequest,
  removeMember,
  setRole,
  transferOwnership,
  type JoinRequest,
  type Member,
} from './organization';
import styles from './Organization.module.css';
import { rolesToGive } from './rules';

function RoleChoices({ value, onChange }: { value: Role; onChange: (role: Role) => void }) {
  const { isOwner } = useAccount();
  return (
    <Choices
      label="Role"
      items={rolesToGive(isOwner).map(({ value, label }) => ({ value: value as Role, label }))}
      value={value}
      onChange={onChange}
    />
  );
}

export function AnswerRequest({ request, onDone }: { request: JoinRequest; onDone: () => Promise<void> }) {
  const [role, chooseRole] = useState<Role>('vo');
  const { working, problem, run } = useAction();
  const answer = async (approve: boolean) => {
    await decideRequest(request.id, approve, role);
    await onDone();
  };
  return (
    <div className={styles.stack}>
      <p className={styles.name}>{request.person_email}</p>
      <Form
        submit="Let in"
        busy="Letting in"
        onSubmit={() => answer(true)}
        more={
          <Button disabled={working} onClick={() => run(() => answer(false))}>
            Turn down
          </Button>
        }
      >
        <RoleChoices value={role} onChange={chooseRole} />
      </Form>
      <Problem text={problem} />
    </div>
  );
}

export function ManageMember({ member, onDone }: { member: Member; onDone: () => Promise<void> }) {
  const { isOwner } = useAccount();
  const [role, chooseRole] = useState(member.role);
  const [step, setStep] = useState<'role' | 'owner' | 'remove'>('role');
  const name = member.name || member.email;
  const back = <Button onClick={() => setStep('role')}>Back</Button>;
  const after = (action: () => Promise<unknown>) => async () => {
    await action();
    await onDone();
  };

  return (
    <EaseHeight part={step}>
      {step === 'role' && (
        <Form
          submit="Save role"
          busy="Saving"
          idle={role === member.role}
          onSubmit={after(() => setRole(member.id, role))}
          more={
            <>
              {isOwner && <Button onClick={() => setStep('owner')}>Make owner</Button>}
              <Button onClick={() => setStep('remove')}>Remove</Button>
            </>
          }
        >
          <RoleChoices value={role} onChange={chooseRole} />
        </Form>
      )}
      {step === 'owner' && (
        <Form
          submit={`Make ${name} the owner`}
          busy="Handing over"
          onSubmit={after(() => transferOwnership(member.id))}
          more={back}
        >
          <p>You stay a Chief Remote Pilot, and only {name} can hand ownership back.</p>
        </Form>
      )}
      {step === 'remove' && (
        <Form
          submit={`Remove ${name}`}
          busy="Removing"
          onSubmit={after(() => removeMember(member.id))}
          more={back}
        >
          <p>{name} loses access to the organization, and their flights stay on record.</p>
        </Form>
      )}
    </EaseHeight>
  );
}
