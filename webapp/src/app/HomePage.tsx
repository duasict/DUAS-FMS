import { useCallback } from 'react';
import { Link } from 'react-router';
import { useAccount } from '../core/account';
import controls from '../core/controls.module.css';
import { LoadedView } from '../core/LoadedView';
import { Page, Panel } from '../core/Page';
import { useLoad } from '../core/useLoad';
import { loadDashboard, standing } from './dashboard';
import styles from './HomePage.module.css';

const day = new Intl.DateTimeFormat(undefined, { dateStyle: 'medium' });

/** What needs attention in the space that is open. */
export function HomePage() {
  const { space, isCrp, organization } = useAccount();
  const dashboard = useLoad(useCallback(() => loadDashboard(space, isCrp), [space, isCrp]));

  return (
    <Page title="Home">
      <LoadedView from={dashboard} outline={[92, 142]}>
        {({ missions, open, aircraft, requests }) => (
          <>
            <div className={styles.numbers}>
              <Number to="/planning" label="Open missions" value={open} />
              <Number to="/maintenance" label="Aircraft ready" value={`${aircraft.ready} of ${aircraft.all}`} />
              {space.kind === 'organization' && isCrp && (
                <Number to="/organization" label="Asking to join" value={requests} />
              )}
            </div>
            <Panel title="Next missions">
              {missions.length === 0 ? (
                <p>Clear skies, nothing planned.</p>
              ) : (
                <ul className={styles.missions}>
                  {missions.map((mission) => (
                    <li key={mission.id} className={styles.mission}>
                      <div className={styles.what}>
                        <strong>{mission.title}</strong>
                        <span className={styles.soft}>
                          {mission.mission_ref} · {mission.location}
                        </span>
                      </div>
                      <span>
                        {day.format(new Date(`${mission.date}T00:00`))}, {mission.time_str}
                      </span>
                      <span className={styles.standing}>{standing(mission, space)}</span>
                    </li>
                  ))}
                </ul>
              )}
            </Panel>
            {!organization && (
              <Panel title="Fly with a team">
                <Link to="/organization" className={`${controls.control} ${styles.team}`}>
                  Join or create an organization
                </Link>
              </Panel>
            )}
          </>
        )}
      </LoadedView>
    </Page>
  );
}

function Number({ to, label, value }: { to: string; label: string; value: number | string }) {
  return (
    <Link to={to} className={`${controls.control} ${styles.number}`}>
      <span className={styles.soft}>{label}</span>
      <span className={styles.value}>{value}</span>
    </Link>
  );
}
