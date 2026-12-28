import { Link } from 'react-router';
import controls from '../core/controls.module.css';
import { Page } from '../core/Page';
import styles from './HomePage.module.css';
import { modules } from './modules';

export function HomePage() {
  return (
    <Page title="Home">
      <div className={styles.grid}>
        {modules.map(({ path, name, icon: Icon }) => (
          <Link key={path} to={path} className={`${controls.control} ${styles.card}`}>
            <Icon aria-hidden />
            {name}
          </Link>
        ))}
      </div>
    </Page>
  );
}
