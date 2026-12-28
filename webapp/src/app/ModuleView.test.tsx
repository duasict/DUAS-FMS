import { cleanup, fireEvent, render, screen } from '@testing-library/react';
import { afterEach, expect, test, vi } from 'vitest';
import { ModuleView } from './ModuleView';

afterEach(cleanup);

const page = (text: string) => ({ default: () => <p>{text}</p> });

test('a module shows once it has loaded', async () => {
  render(<ModuleView name="Planning" load={async () => page('Missions')} />);
  expect(screen.getByRole('status', { name: 'Loading Planning' })).toBeTruthy();
  expect(await screen.findByText('Missions')).toBeTruthy();
});

test('a module that fails leaves the others working, and can be retried', async () => {
  vi.spyOn(console, 'error').mockImplementation(() => {});
  const load = vi.fn().mockRejectedValueOnce(new Error('offline')).mockResolvedValue(page('Missions'));
  render(
    <>
      <ModuleView name="Planning" load={load} />
      <ModuleView name="Flight" load={async () => page('Flights')} />
    </>,
  );
  const retry = await screen.findByRole('button', { name: 'Try again' });
  expect(await screen.findByText('Flights')).toBeTruthy();
  expect(screen.queryByText('Missions')).toBeNull();

  fireEvent.click(retry);
  expect(await screen.findByText('Missions')).toBeTruthy();
  expect(screen.queryByRole('button', { name: 'Try again' })).toBeNull();
});

test('a module that breaks while showing is caught too', async () => {
  vi.spyOn(console, 'error').mockImplementation(() => {});
  const Broken = () => {
    throw new Error('bug');
  };
  render(<ModuleView name="Flight" load={async () => ({ default: Broken })} />);
  expect(await screen.findByRole('alert')).toBeTruthy();
});
