import { useAccount } from '../../core/account';
import { NoOrganization } from './NoOrganization';
import { TeamPage } from './TeamPage';

export function OrganizationPage() {
  const { organization } = useAccount();
  return organization ? <TeamPage organization={organization} /> : <NoOrganization />;
}
