-- Every choice the apps offer (shared/options.json) must be accepted by the
-- database. Expects :options to hold the file's text.
CREATE TEMP TABLE option_results(ok BOOLEAN, what TEXT);

INSERT INTO option_results
SELECT coalesce(NOT EXISTS (
         SELECT 1 FROM jsonb_array_elements(:'options'::jsonb -> list) o
         WHERE position(quote_literal(o->>'value') IN def) = 0), false),
       'options: ' || list || ' fits ' || tbl || '.' || col
FROM (VALUES
  ('memberRoles',           'profiles',         'role'),
  ('crewRoles',             'mission_crew',     'role'),
  ('missionStatuses',       'missions',         'status'),
  ('incidentSeverities',    'incident_reports', 'severity'),
  ('aircraftTypes',         'aircraft',         'type'),
  ('aircraftStatuses',      'aircraft',         'status'),
  ('maintenanceTypes',      'maintenance_logs', 'maintenance_type'),
  ('airworthinessStatuses', 'maintenance_logs', 'airworthiness_status'),
  ('batteryStatuses',       'battery_logs',     'status')
) AS pairs(list, tbl, col)
LEFT JOIN LATERAL (
  SELECT pg_get_constraintdef(oid) AS def FROM pg_constraint
  WHERE conrelid = ('public.' || tbl)::regclass AND contype = 'c'
    AND conname = tbl || '_' || col || '_check'
) c ON true;

\pset format unaligned
\pset tuples_only on
SELECT CASE WHEN ok THEN 'pass  ' ELSE 'FAIL  ' END || what FROM option_results;
SELECT count(*) FILTER (WHERE ok) || ' passed, ' || count(*) FILTER (WHERE NOT ok) || ' failed' FROM option_results;
