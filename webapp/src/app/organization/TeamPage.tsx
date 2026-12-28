import { useCallback, useState } from 'react';
import { roleName, useAccount, type Organization } from '../../core/account';
import { Dialog, useDialog } from '../../core/Dialog';
import { Field, Form, Problem, useAction } from '../../core/Form';
import { Choices } from '../../core/Choices';
import { LoadedView } from '../../core/LoadedView';
import { Button, Page, Panel } from '../../core/Page';
import { options } from '../../core/shared';
import { useLoad } from '../../core/useLoad';
import { AnswerRequest, ManageMember } from './MemberDialogs';
import {
  leaveOrganization,
  loadTeam,
  newJoinCode,
  saveOrganization,
  type JoinRequest,
  type Member,
  type Team,
} from './organization';
import styles from './Organization.module.css';
import { canManage, describe } from './rules';

const historyStep = 10;

export function TeamPage({ organization }: { organization: Organization }) {
  const { profile, isCrp, isOwner, refresh } = useAccount();
  const [length, setLength] = useState(historyStep);
  const team = useLoad(
    useCallback(() => loadTeam(organization.id, isCrp, length), [organization.id, isCrp, length]),
  );
  const member = useDialog<Member>();
  const request = useDialog<JoinRequest>();
  const me = { id: profile.id, isCrp, isOwner };

  // After a change, what this person may do can be different too.
  const changed = async () => {
    member.close();
    request.close();
    await Promise.all([team.reload(), refresh()]);
  };

  return (
    <Page title={organization.name}>
      <LoadedView from={team} outline={isCrp ? [142, 240, 300] : [240, 142]}>
        {({ members, requests, code, history }) => (
          <>
            {requests.length > 0 && (
              <Panel title="Asking to join">
                <ul className={styles.list}>
                  {requests.map((one) => (
                    <li key={one.id} className={styles.row}>
                      <Person name={one.person_name} about={one.person_email} />
                      <Button aria-label={`Answer ${one.person_name}`} onClick={() => request.show(one)}>
                        Answer
                      </Button>
                    </li>
                  ))}
                </ul>
              </Panel>
            )}
            {isCrp && <JoinCode code={code} onChanged={team.reload} />}
            <Panel title="Members">
              <ul className={styles.list}>
                {members.map((one) => (
                  <li key={one.id} className={styles.row}>
                    <Person
                      name={one.name || one.email}
                      about={[one.unit, one.email, one.phone].filter(Boolean).join(' · ')}
                    />
                    <span className={styles.role}>
                      {one.id === organization.owner_id ? `Owner, ${roleName(one.role)}` : roleName(one.role)}
                    </span>
                    {canManage(me, one) && (
                      <Button aria-label={`Manage ${one.name || one.email}`} onClick={() => member.show(one)}>
                        Manage
                      </Button>
                    )}
                  </li>
                ))}
              </ul>
            </Panel>
            {isCrp && <Details organization={organization} onSaved={refresh} />}
            {isCrp && (
              <History history={history} length={length} onMore={() => setLength(length + historyStep)} />
            )}
            {!isOwner && <Leave name={organization.name} onLeft={refresh} />}
          </>
        )}
      </LoadedView>
      <Dialog open={member.open} title={member.about?.name || 'Member'} onClose={member.close}>
        {member.about && <ManageMember key={member.turn} member={member.about} onDone={changed} />}
      </Dialog>
      <Dialog open={request.open} title={request.about?.person_name || 'Request'} onClose={request.close}>
        {request.about && <AnswerRequest key={request.turn} request={request.about} onDone={changed} />}
      </Dialog>
    </Page>
  );
}

function Person({ name, about }: { name: string; about: string }) {
  return (
    <div className={styles.person}>
      <strong className={styles.name}>{name}</strong>
      <span className={styles.about}>{about}</span>
    </div>
  );
}

function JoinCode({ code, onChanged }: { code: string; onChanged: () => Promise<void> }) {
  const { working, problem, run } = useAction();
  const [copied, setCopied] = useState('');
  return (
    <Panel
      title="Join code"
      info="Whoever has it can ask to join. A new code stops the old one, in case it leaked."
    >
      <div className={styles.stack}>
        <div className={styles.row}>
          <span className={styles.code}>{code}</span>
          <div className={styles.buttons}>
            <Button
              onClick={() =>
                run(async () => {
                  await navigator.clipboard.writeText(code);
                  setCopied(code);
                })
              }
            >
              {copied === code ? 'Copied' : 'Copy'}
            </Button>
            <Button
              disabled={working}
              onClick={() =>
                run(async () => {
                  await newJoinCode();
                  await onChanged();
                })
              }
            >
              New code
            </Button>
          </div>
        </div>
        <Problem text={problem} />
      </div>
    </Panel>
  );
}

function Details({ organization, onSaved }: { organization: Organization; onSaved: () => Promise<void> }) {
  const [name, setName] = useState(organization.name);
  const [prefix, setPrefix] = useState(organization.mission_prefix);
  const [color, setColor] = useState(organization.primary_color);
  const same =
    name.trim() === organization.name &&
    prefix === organization.mission_prefix &&
    color === organization.primary_color;
  return (
    <Panel title="Details">
      <Form
        submit="Save"
        busy="Saving"
        idle={same}
        onSubmit={async () => {
          await saveOrganization(organization.id, {
            name: name.trim(),
            mission_prefix: prefix,
            primary_color: color,
          });
          await onSaved();
        }}
      >
        <Field
          label="Name"
          pattern=".*\S.*"
          title="A name"
          required
          maxLength={80}
          value={name}
          onChange={setName}
        />
        <Field
          label="Mission prefix"
          info={`The start of every new mission number, such as ${prefix || 'UAS'}-2027-001.`}
          pattern="[A-Z0-9]{1,8}"
          title="1 to 8 letters or digits"
          required
          value={prefix}
          onChange={(text) => setPrefix(text.toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 8))}
        />
        <Choices
          label="Colour"
          items={options.organizationColors.map((one) => ({ ...one, color: one.value }))}
          value={color}
          onChange={setColor}
        />
      </Form>
    </Panel>
  );
}

const moment = new Intl.DateTimeFormat(undefined, { dateStyle: 'medium', timeStyle: 'short' });

function History({ history, length, onMore }: { history: Team['history']; length: number; onMore: () => void }) {
  return (
    <Panel title="History">
      <ul className={styles.list}>
        {history.map((entry) => (
          <li key={entry.id} className={styles.row}>
            <Person name={describe(entry)} about={moment.format(new Date(entry.created_at))} />
          </li>
        ))}
      </ul>
      {history.length >= length && (
        <div className={styles.more}>
          <Button onClick={onMore}>Show older</Button>
        </div>
      )}
    </Panel>
  );
}

function Leave({ name, onLeft }: { name: string; onLeft: () => Promise<void> }) {
  const dialog = useDialog<string>();
  return (
    <Panel title="Leave the organization">
      <Button onClick={() => dialog.show(name)}>Leave</Button>
      <Dialog open={dialog.open} title={`Leave ${name}?`} onClose={dialog.close}>
        <Form
          key={dialog.turn}
          submit={`Leave ${name}`}
          busy="Leaving"
          onSubmit={async () => {
            await leaveOrganization();
            await onLeft();
          }}
          more={<Button onClick={dialog.close}>Stay</Button>}
        >
          <p>You lose access to its records, and need the join code to come back.</p>
        </Form>
      </Dialog>
    </Panel>
  );
}
