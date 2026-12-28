import type { Role } from '../../core/account';
import { roleName } from '../../core/account';
import { options, type Option } from '../../core/shared';

export interface HistoryEvent {
  id: number;
  event: string;
  person_name: string;
  actor_name: string;
  old_role: string | null;
  new_role: string | null;
  created_at: string;
}

/** The roles someone may hand out. Only the owner makes CRPs. */
export function rolesToGive(isOwner: boolean): Option[] {
  return options.memberRoles.filter(({ value }) => isOwner || value !== 'crp');
}

interface Me {
  id: string;
  isCrp: boolean;
  isOwner: boolean;
}

/** Whether someone may change the role of a member, or remove them. */
export function canManage(me: Me, member: { id: string; role: Role }): boolean {
  if (member.id === me.id) return false;
  return me.isOwner || (me.isCrp && member.role !== 'crp');
}

/** One line of the membership history, as a sentence. */
export function describe(entry: HistoryEvent): string {
  const person = entry.person_name || 'Someone';
  const actor = entry.actor_name || 'Someone';
  switch (entry.event) {
    case 'founded':
      return `${actor} created the organization`;
    case 'requested':
      return `${person} asked to join`;
    case 'withdrawn':
      return `${person} withdrew their request`;
    case 'approved':
      return `${actor} let ${person} in as ${roleName(entry.new_role)}`;
    case 'rejected':
      return `${actor} turned down ${person}`;
    case 'role_changed':
      return `${actor} changed ${person} from ${roleName(entry.old_role)} to ${roleName(entry.new_role)}`;
    case 'ownership_transferred':
      return `${actor} made ${person} the owner`;
    case 'removed':
      return `${actor} removed ${person}`;
    case 'left':
      return `${person} left`;
    case 'code_changed':
      return `${actor} changed the join code`;
    default:
      return entry.event;
  }
}
