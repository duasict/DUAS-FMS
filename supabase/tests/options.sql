-- Every choice the apps offer (shared/options.json) must be accepted by the
-- database. Expects :options to hold the file's text.
INSERT INTO results(ok, what)
SELECT coalesce(NOT EXISTS (
         SELECT 1 FROM jsonb_array_elements(:'options'::jsonb -> list) o
         WHERE position(quote_literal(o->>'value') IN def) = 0), false),
       'options: ' || list || ' fits ' || tbl || '.' || col
FROM (VALUES
  ('memberRoles',           'profiles',         'role'),
  ('incidentSeverities',    'incident_reports', 'severity'),
  ('aircraftTypes',         'aircraft',         'type'),
  ('aircraftStatuses',      'aircraft',         'status'),
  ('maintenanceTypes',      'maintenance_logs', 'maintenance_type'),
  ('airworthinessStatuses', 'maintenance_logs', 'airworthiness_status'),
  ('batteryStatuses',       'battery_logs',     'status'),
  ('equipmentConditions',   'equipment',        'condition')
) AS pairs(list, tbl, col)
LEFT JOIN LATERAL (
  SELECT pg_get_constraintdef(oid) AS def FROM pg_constraint
  WHERE conrelid = ('public.' || tbl)::regclass AND contype = 'c'
    AND conname = tbl || '_' || col || '_check'
) c ON true;

SELECT t('options: crewRoles fit the crew of a mission', NOT EXISTS (
  SELECT 1 FROM jsonb_array_elements(:'options'::jsonb -> 'crewRoles') o
  WHERE NOT crew_ok(jsonb_build_array(jsonb_build_object('role', o->>'value', 'name', 'n', 'user_id', NULL)))));
SELECT t('options: documentTypes fit the documents of a mission', NOT EXISTS (
  SELECT 1 FROM jsonb_array_elements(:'options'::jsonb -> 'documentTypes') o
  WHERE NOT documents_ok(jsonb_build_object('d', jsonb_build_object('type', o->>'value', 'path', 'p')))));
SELECT t('options: missionStatuses are the ones a mission can have', (
  SELECT bool_and(position(quote_literal(o->>'value') IN pg_get_expr(d.adbin, d.adrelid)) > 0)
  FROM jsonb_array_elements(:'options'::jsonb -> 'missionStatuses') o, pg_attrdef d
  JOIN pg_attribute a ON a.attrelid = d.adrelid AND a.attnum = d.adnum
  WHERE a.attrelid = 'missions'::regclass AND a.attname = 'status'));
SELECT t('risk: the approval limit matches shared/risk.json', approval_from() = (:'risk'::jsonb ->> 'approvalFrom')::int);
