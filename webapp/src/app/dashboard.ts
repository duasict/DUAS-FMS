import type { Space } from '../core/account';
import { cloud, take } from '../core/cloud';
import { needsApproval } from '../core/shared';
import { recordsOf } from '../core/spaces';

export interface MissionLine {
  id: string;
  mission_ref: string;
  title: string;
  date: string;
  time_str: string;
  location: string;
  status: string;
  risk: number;
  approval: string;
}

export interface Dashboard {
  missions: MissionLine[];
  /** How many missions are open in all, also those that are not listed. */
  open: number;
  aircraft: { ready: number; all: number };
  requests: number;
}

const listed = 6;

/** The missions still to fly, the soonest first, and the state of the fleet. */
export async function loadDashboard(space: Space, isCrp: boolean): Promise<Dashboard> {
  const here = recordsOf(space);
  const [missions, aircraft, requests] = await Promise.all([
    cloud
      .from('missions')
      .select('id,mission_ref,title,date,time_str,location,status,risk,approval', { count: 'exact' })
      .match(here)
      .in('status', ['planning', 'in_progress'])
      .order('date')
      .order('time_str')
      .limit(listed),
    cloud.from('aircraft').select('status').match({ ...here, archived: false }).then(take),
    space.kind === 'organization' && isCrp
      ? cloud.from('join_requests').select('id').match({ ...here, status: 'pending' }).then(take)
      : [],
  ]);
  return {
    missions: take(missions),
    open: missions.count ?? 0,
    aircraft: {
      ready: aircraft.filter(({ status }) => status === 'serviceable').length,
      all: aircraft.length,
    },
    requests: requests.length,
  };
}

/** Where a mission stands, in a few words. */
export function standing(mission: Pick<MissionLine, 'status' | 'risk' | 'approval'>, space: Space): string {
  if (mission.status === 'in_progress') return 'In progress';
  if (space.kind === 'personal' || !needsApproval([mission.risk])) return 'Planned';
  if (mission.approval === 'rejected') return 'Not approved';
  return mission.approval ? 'Approved' : 'Waiting for approval';
}
