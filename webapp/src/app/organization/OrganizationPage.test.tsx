import { cleanup, fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import { afterEach, beforeAll, beforeEach, expect, test, vi } from 'vitest';
import { AccountContext, type Organization, type Profile } from '../../core/account';
import * as api from './organization';
import { OrganizationPage } from './OrganizationPage';

vi.mock('./organization');
const cloud = vi.mocked(api);
const refresh = vi.fn();

beforeAll(() => {
  HTMLDialogElement.prototype.showModal ??= function (this: HTMLDialogElement) {
    this.open = true;
  };
  HTMLDialogElement.prototype.close ??= function (this: HTMLDialogElement) {
    this.open = false;
  };
});
beforeEach(() => {
  vi.resetAllMocks();
  cloud.loadMyRequest.mockResolvedValue(null);
});
afterEach(cleanup);

const team = { id: 'o1', name: 'Sky Team', owner_id: 'ana', mission_prefix: 'SKY', primary_color: '#333AFF' };
const member = (id: string, role: Profile['role']) => ({
  id,
  name: id === 'ana' ? 'Ana' : id === 'ben' ? 'Ben' : 'Cy',
  email: `${id}@example.com`,
  phone: '',
  unit: '',
  role,
});

function show(id: string, role: Profile['role'], organization: Organization | null) {
  const profile = { ...member(id, role), organization_id: organization?.id ?? null } as Profile;
  render(
    <AccountContext
      value={{
        profile,
        organization,
        isCrp: organization !== null && role === 'crp',
        isOwner: organization?.owner_id === id,
        space: { kind: 'personal', id, name: 'Personal' },
        openSpace: vi.fn(),
        refresh,
      }}
    >
      <OrganizationPage />
    </AccountContext>,
  );
}
const press = (name: string) => fireEvent.click(screen.getByRole('button', { name }));

test('joining shows whose code it is before asking', async () => {
  cloud.findOrganization.mockResolvedValue({ status: 'found', name: 'Sky Team' });
  cloud.requestToJoin.mockResolvedValue({ status: 'requested' });
  show('cy', 'vo', null);
  fireEvent.change(await screen.findByLabelText('Join code'), { target: { value: 'abcd2345' } });
  press('Find');
  await screen.findByText('Sky Team');
  expect(cloud.findOrganization).toHaveBeenCalledWith('ABCD-2345');
  expect(cloud.requestToJoin).not.toHaveBeenCalled();
  cloud.loadMyRequest.mockResolvedValue('Sky Team');
  press('Ask to join');
  await screen.findByRole('button', { name: 'Withdraw' });
  expect(cloud.requestToJoin).toHaveBeenCalledWith('ABCD-2345');
});

test('a wrong code and too many wrong codes say different things', async () => {
  cloud.findOrganization.mockResolvedValueOnce({ status: 'not_found' }).mockResolvedValue({ status: 'blocked' });
  show('cy', 'vo', null);
  fireEvent.change(await screen.findByLabelText('Join code'), { target: { value: 'ABCD-2345' } });
  press('Find');
  await waitFor(() => expect(screen.getByRole('alert').textContent).toContain('No organization'));
  press('Find');
  await waitFor(() => expect(screen.getByRole('alert').textContent).toContain('15 minutes'));
});

test('a CRP answers a request with a role, and cannot touch the owner', async () => {
  cloud.loadTeam.mockResolvedValue({
    members: [member('ana', 'crp'), member('ben', 'crp')],
    requests: [{ id: 'r1', person_name: 'Cy', person_email: 'cy@example.com' }],
    code: 'ABCD-2345',
    history: [],
  });
  show('ben', 'crp', team);
  await screen.findByText('ABCD-2345');
  expect(screen.queryByRole('button', { name: /Manage/ })).toBeNull();

  press('Answer Cy');
  const dialog = within(await screen.findByRole('dialog'));
  expect(dialog.queryByLabelText('Chief Remote Pilot')).toBeNull();
  fireEvent.click(dialog.getByLabelText('Technician'));
  fireEvent.click(dialog.getByRole('button', { name: 'Let in' }));
  await waitFor(() => expect(cloud.decideRequest).toHaveBeenCalledWith('r1', true, 'tech'));
});

test('removing a member asks first', async () => {
  cloud.loadTeam.mockResolvedValue({
    members: [member('ana', 'crp'), member('cy', 'vo')],
    requests: [],
    code: 'ABCD-2345',
    history: [],
  });
  show('ana', 'crp', team);
  fireEvent.click(await screen.findByRole('button', { name: 'Manage Cy' }));
  press('Remove');
  expect(cloud.removeMember).not.toHaveBeenCalled();
  press('Remove Cy');
  await waitFor(() => expect(cloud.removeMember).toHaveBeenCalledWith('cy'));
});

test('a member sees the others, and can leave', async () => {
  cloud.loadTeam.mockResolvedValue({
    members: [member('ana', 'crp'), member('cy', 'vo')],
    requests: [],
    code: '',
    history: [],
  });
  show('cy', 'vo', team);
  await screen.findByText('Ana');
  expect(cloud.loadTeam).toHaveBeenCalledWith('o1', false, expect.any(Number));
  expect(screen.queryByText('Join code')).toBeNull();
  press('Leave');
  press('Leave Sky Team');
  await waitFor(() => expect(cloud.leaveOrganization).toHaveBeenCalled());
  await waitFor(() => expect(refresh).toHaveBeenCalled());
});
