import { FileText, Plane, Route, Wrench, type LucideIcon } from 'lucide-react';
import type { ModuleLoader } from './ModuleView';

interface Module {
  path: string;
  name: string;
  icon: LucideIcon;
  load: ModuleLoader;
}

// Each module is its own download, so one that fails leaves the others working.
export const modules: Module[] = [
  { path: '/planning', name: 'Planning', icon: Route, load: () => import('../modules/planning') },
  { path: '/flight', name: 'Flight', icon: Plane, load: () => import('../modules/flight') },
  {
    path: '/maintenance',
    name: 'Maintenance',
    icon: Wrench,
    load: () => import('../modules/maintenance'),
  },
  { path: '/reports', name: 'Reports', icon: FileText, load: () => import('../modules/reports') },
];
