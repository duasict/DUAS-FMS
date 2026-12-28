-- Missions, aircraft, equipment and logs keep every version.
--   * they are saved through save_record(), which compares the version a person
--     started from with the latest one, combines the two or asks for a choice
--   * a mission is one record: its flight plan, crew, HIRA and documents are
--     part of it
--   * the cloud hands out the mission numbers
--   * an approval belongs to the version the CRP saw
--   * logs are corrected or voided with a reason, and nothing is deleted
-- Safe to run more than once.

-- Records from before the history would have no first version.
DO $$
DECLARE
  t     TEXT;
  found BOOLEAN;
BEGIN
  IF to_regclass('public.record_versions') IS NOT NULL THEN
    RETURN;
  END IF;
  FOREACH t IN ARRAY ARRAY[
    'missions', 'mission_crew', 'flight_plans', 'hira_rows', 'mission_documents',
    'concurrences', 'p2p_sessions', 'aircraft', 'equipment', 'battery_logs',
    'maintenance_logs', 'flight_logs', 'incident_reports', 'alerts'
  ] LOOP
    IF to_regclass('public.' || t) IS NOT NULL THEN
      EXECUTE format('SELECT EXISTS (SELECT 1 FROM public.%I)', t) INTO found;
      IF found THEN
        RAISE EXCEPTION 'Table % has records, which this migration does not convert', t;
      END IF;
    END IF;
  END LOOP;
END $$;

-- ── Checks on the parts of a mission ─────────────────────────────────────────
-- From this risk on, a CRP has to approve. Same as in shared/risk.json.
CREATE OR REPLACE FUNCTION public.approval_from()
RETURNS INT LANGUAGE sql IMMUTABLE AS $$ SELECT 9 $$;

CREATE OR REPLACE FUNCTION public.hira_ok(hira JSONB)
RETURNS BOOLEAN LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
  RETURN jsonb_typeof(hira) = 'array' AND NOT EXISTS (
    SELECT 1 FROM jsonb_array_elements(hira) h
    WHERE (btrim(h->>'hazard') <> ''
      AND h->>'likelihood' ~ '^[1-5]$' AND h->>'impact' ~ '^[1-5]$') IS NOT TRUE);
END;
$$;

-- The highest likelihood × impact, 0 without hazards.
CREATE OR REPLACE FUNCTION public.hira_risk(hira JSONB)
RETURNS INT LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
  RETURN COALESCE((SELECT max((h->>'likelihood')::INT * (h->>'impact')::INT)
    FROM jsonb_array_elements(hira) h), 0);
END;
$$;

CREATE OR REPLACE FUNCTION public.crew_ok(crew JSONB)
RETURNS BOOLEAN LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
  RETURN jsonb_typeof(crew) = 'array' AND NOT EXISTS (
    SELECT 1 FROM jsonb_array_elements(crew) c
    WHERE (btrim(c->>'name') <> '' AND c->>'role' IN ('rpic', 'vo', 'gcs', 'tech')) IS NOT TRUE)
    AND (SELECT count(*) FROM jsonb_array_elements(crew) c WHERE c->>'role' = 'rpic') <= 1;
END;
$$;

-- Documents are kept under an id, so that two people can each add one.
CREATE OR REPLACE FUNCTION public.documents_ok(documents JSONB)
RETURNS BOOLEAN LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
  RETURN jsonb_typeof(documents) = 'object' AND NOT EXISTS (
    SELECT 1 FROM jsonb_each(documents) d
    WHERE (d.value->>'path' <> ''
      AND d.value->>'type' IN ('travel_order', 'site_permission', 'property_owner')) IS NOT TRUE);
END;
$$;

-- ── Missions ─────────────────────────────────────────────────────────────────
DROP TRIGGER IF EXISTS trg_missions_guard_decision ON public.missions;
DROP FUNCTION IF EXISTS public.guard_mission_decision();
DROP TABLE IF EXISTS public.mission_crew, public.flight_plans, public.hira_rows,
  public.mission_documents, public.concurrences, public.p2p_sessions;

ALTER TABLE public.missions
  -- Follows from the crew, the aircraft, the HIRA and the flight records.
  DROP COLUMN IF EXISTS aircraft_name,
  DROP COLUMN IF EXISTS aircraft_type,
  DROP COLUMN IF EXISTS duration,
  DROP COLUMN IF EXISTS takeoff_time,
  DROP COLUMN IF EXISTS landing_time,
  DROP COLUMN IF EXISTS crp_advisory_notes,
  DROP COLUMN IF EXISTS crp_concurrence_required,
  DROP COLUMN IF EXISTS crp_concurrence_status,
  DROP COLUMN IF EXISTS has_flight_plan_complete,
  DROP COLUMN IF EXISTS has_hira_complete,
  DROP COLUMN IF EXISTS has_equipment_complete,
  DROP COLUMN IF EXISTS has_fit_to_fly_complete,
  DROP COLUMN IF EXISTS has_preflight_complete,
  DROP COLUMN IF EXISTS has_inflight_complete,
  DROP COLUMN IF EXISTS has_postflight_complete,
  DROP COLUMN IF EXISTS has_flightlog_complete,
  DROP COLUMN IF EXISTS has_documents_complete,
  DROP CONSTRAINT IF EXISTS missions_ref_org_unique,
  ADD COLUMN IF NOT EXISTS advisory_notes        TEXT NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS crew                  JSONB NOT NULL DEFAULT '[]',
  ADD COLUMN IF NOT EXISTS documents             JSONB NOT NULL DEFAULT '{}',
  ADD COLUMN IF NOT EXISTS hira                  JSONB NOT NULL DEFAULT '[]',
  -- Flight plan (Annex B)
  ADD COLUMN IF NOT EXISTS area_of_operation     TEXT NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS wind_speed            FLOAT8,
  ADD COLUMN IF NOT EXISTS visibility            FLOAT8,
  ADD COLUMN IF NOT EXISTS weather_forecast      TEXT,
  ADD COLUMN IF NOT EXISTS airspace_class        TEXT,
  ADD COLUMN IF NOT EXISTS notams                TEXT,
  ADD COLUMN IF NOT EXISTS airspace_restrictions TEXT,
  ADD COLUMN IF NOT EXISTS mission_objectives    TEXT,
  ADD COLUMN IF NOT EXISTS contingency_plan      TEXT,
  ADD COLUMN IF NOT EXISTS coverage_area_geojson TEXT,
  -- Set by the functions below, never by a save.
  ADD COLUMN IF NOT EXISTS cancelled             BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS approval              TEXT NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS started_at            TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS completed_at          TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS flown_version         INT,
  ADD COLUMN IF NOT EXISTS late_entry_by         UUID REFERENCES public.profiles(id) ON DELETE SET NULL;

ALTER TABLE public.missions
  DROP CONSTRAINT IF EXISTS missions_crew_check,
  ADD CONSTRAINT missions_crew_check CHECK (public.crew_ok(crew)),
  DROP CONSTRAINT IF EXISTS missions_documents_check,
  ADD CONSTRAINT missions_documents_check CHECK (public.documents_ok(documents)),
  DROP CONSTRAINT IF EXISTS missions_hira_check,
  ADD CONSTRAINT missions_hira_check CHECK (public.hira_ok(hira)),
  DROP CONSTRAINT IF EXISTS missions_approval_check,
  ADD CONSTRAINT missions_approval_check
    CHECK (approval IN ('', 'approved', 'approved_offline', 'rejected'));

-- The status and the risk follow from the rest, so they cannot disagree with it.
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_attribute
      WHERE attrelid = 'public.missions'::regclass AND attname = 'status' AND attgenerated = 's') THEN
    ALTER TABLE public.missions DROP COLUMN status;
    ALTER TABLE public.missions ADD COLUMN status TEXT GENERATED ALWAYS AS (
      CASE WHEN completed_at IS NOT NULL THEN 'completed'
           WHEN started_at IS NOT NULL THEN 'in_progress'
           WHEN cancelled THEN 'cancelled'
           ELSE 'planning' END) STORED;
  END IF;
END $$;
ALTER TABLE public.missions
  ADD COLUMN IF NOT EXISTS risk INT GENERATED ALWAYS AS (public.hira_risk(hira)) STORED;
CREATE INDEX IF NOT EXISTS idx_missions_status ON public.missions(status);

COMMENT ON COLUMN public.missions.late_entry_by IS 'The CRP who entered the flight later, because a phone was lost or broken.';
COMMENT ON COLUMN public.missions.approval IS 'approved_offline = given phone to phone, until that CRP confirms it.';

-- ── Aircraft, equipment and logs ─────────────────────────────────────────────
ALTER TABLE public.aircraft
  DROP COLUMN IF EXISTS photo_url,
  ADD COLUMN IF NOT EXISTS photo_path TEXT,
  ADD COLUMN IF NOT EXISTS archived   BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE public.equipment
  ADD COLUMN IF NOT EXISTS photo_path TEXT,
  ADD COLUMN IF NOT EXISTS archived   BOOLEAN NOT NULL DEFAULT FALSE,
  DROP CONSTRAINT IF EXISTS equipment_condition_check,
  ADD CONSTRAINT equipment_condition_check
    CHECK (condition IN ('serviceable', 'unserviceable', 'retired')),
  -- Refused a second piece of equipment without a code.
  DROP CONSTRAINT IF EXISTS equipment_code_org_unique;
CREATE UNIQUE INDEX IF NOT EXISTS equipment_code_org_unique
  ON public.equipment(equipment_code, organization_id) WHERE equipment_code <> '';
DROP POLICY IF EXISTS "org_rls" ON public.equipment;

DO $$
DECLARE
  t TEXT;
BEGIN
  FOREACH t IN ARRAY ARRAY['missions', 'aircraft', 'equipment', 'battery_logs',
      'maintenance_logs', 'flight_logs', 'incident_reports'] LOOP
    EXECUTE format('ALTER TABLE public.%I
      ADD COLUMN IF NOT EXISTS version    INT NOT NULL DEFAULT 0,
      ADD COLUMN IF NOT EXISTS created_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
      ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()', t);
    EXECUTE format('DROP TRIGGER IF EXISTS %I ON public.%I', 'trg_' || t || '_updated_at', t);
    EXECUTE format('CREATE TRIGGER %I BEFORE UPDATE ON public.%I
      FOR EACH ROW EXECUTE FUNCTION public.set_updated_at()', 'trg_' || t || '_updated_at', t);
  END LOOP;
  FOREACH t IN ARRAY ARRAY['battery_logs', 'maintenance_logs', 'flight_logs', 'incident_reports'] LOOP
    EXECUTE format('ALTER TABLE public.%I
      ADD COLUMN IF NOT EXISTS voided_at   TIMESTAMPTZ,
      ADD COLUMN IF NOT EXISTS voided_by   UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
      ADD COLUMN IF NOT EXISTS void_reason TEXT NOT NULL DEFAULT %L', t, '');
  END LOOP;
END $$;

-- As in schema.sql. The live project had these as optional.
ALTER TABLE public.battery_logs
  ALTER COLUMN battery_type SET DEFAULT '', ALTER COLUMN battery_type SET NOT NULL,
  ALTER COLUMN cell_voltages SET DEFAULT '', ALTER COLUMN cell_voltages SET NOT NULL;
ALTER TABLE public.maintenance_logs
  ALTER COLUMN photo_paths SET DEFAULT '', ALTER COLUMN photo_paths SET NOT NULL;
ALTER TABLE public.incident_reports
  ALTER COLUMN photo_paths SET DEFAULT '', ALTER COLUMN photo_paths SET NOT NULL;

-- ── Organization settings ────────────────────────────────────────────────────
ALTER TABLE public.organizations
  ADD COLUMN IF NOT EXISTS mission_prefix TEXT NOT NULL DEFAULT 'UAS'
    CHECK (mission_prefix ~ '^[A-Z0-9]{1,8}$'),
  ADD COLUMN IF NOT EXISTS primary_color TEXT NOT NULL DEFAULT '#333AFF'
    CHECK (primary_color ~ '^#[0-9A-F]{6}$');
GRANT UPDATE (mission_prefix, primary_color) ON public.organizations TO authenticated;

-- ── History ──────────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.record_versions (
  id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  kind            TEXT NOT NULL,          -- the table of the record
  record_id       UUID NOT NULL,
  number          INT,                    -- none for a change that was set aside
  action          TEXT NOT NULL
                    CHECK (action IN ('created', 'changed', 'restored', 'flown', 'corrected',
                                      'voided', 'set_aside')),
  changed         TEXT[] NOT NULL DEFAULT '{}',
  data            JSONB NOT NULL,         -- the whole record, or the values set aside
  base_number     INT,                    -- the version this started from
  restored_from   INT,
  combined        BOOLEAN NOT NULL DEFAULT FALSE,
  clears_approval BOOLEAN NOT NULL DEFAULT FALSE,
  reason          TEXT NOT NULL DEFAULT '',
  device          TEXT NOT NULL CHECK (device IN ('web', 'phone')),
  saved_by        UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  saved_by_name   TEXT NOT NULL DEFAULT '',
  made_at         TIMESTAMPTZ NOT NULL,   -- earlier than saved_at when made without signal
  saved_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  organization_id UUID REFERENCES public.organizations(id),
  person_id       UUID REFERENCES public.profiles(id) ON DELETE CASCADE,
  CHECK (num_nonnulls(organization_id, person_id) = 1),
  UNIQUE (record_id, number)
);
COMMENT ON TABLE public.record_versions IS 'Only ever added to, by the functions that save records.';
CREATE INDEX IF NOT EXISTS idx_record_versions_org ON public.record_versions(organization_id, id);
CREATE INDEX IF NOT EXISTS idx_record_versions_person ON public.record_versions(person_id, id);

CREATE TABLE IF NOT EXISTS public.mission_approvals (
  id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  mission_id      UUID NOT NULL REFERENCES public.missions(id) ON DELETE CASCADE,
  version         INT NOT NULL,           -- the version the CRP saw
  decision        TEXT NOT NULL CHECK (decision IN ('approved', 'approved_offline', 'rejected')),
  notes           TEXT NOT NULL DEFAULT '',
  decided_by      UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  decided_by_name TEXT NOT NULL DEFAULT '',
  decided_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  organization_id UUID NOT NULL REFERENCES public.organizations(id)
);
COMMENT ON TABLE public.mission_approvals IS 'Only ever added to, by the functions that decide on a mission.';
CREATE INDEX IF NOT EXISTS idx_mission_approvals_mission ON public.mission_approvals(mission_id, id);

-- The last number of each year, for each organization or person.
CREATE TABLE IF NOT EXISTS public.mission_numbers (
  space_id UUID NOT NULL,
  year     INT NOT NULL,
  last     INT NOT NULL,
  PRIMARY KEY (space_id, year)
);

-- What each save was answered, so that one sent twice counts once.
CREATE TABLE IF NOT EXISTS public.finished_saves (
  save_id    UUID PRIMARY KEY,
  user_id    UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  answer     JSONB NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ── Who can read and change these ────────────────────────────────────────────
ALTER TABLE public.record_versions   ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.mission_approvals ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.mission_numbers   ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.finished_saves    ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.record_versions, public.mission_approvals, public.mission_numbers,
  public.finished_saves, public.missions, public.aircraft, public.equipment,
  public.battery_logs, public.maintenance_logs, public.incident_reports, public.alerts
  FROM anon, authenticated;
GRANT SELECT ON public.record_versions, public.mission_approvals, public.missions,
  public.aircraft, public.equipment, public.battery_logs, public.maintenance_logs,
  public.incident_reports TO authenticated;

DO $$
DECLARE
  t TEXT;
BEGIN
  FOREACH t IN ARRAY ARRAY['record_versions', 'missions', 'aircraft', 'equipment',
      'battery_logs', 'maintenance_logs', 'incident_reports'] LOOP
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', t || '_own_spaces', t);
    EXECUTE format('CREATE POLICY %I ON public.%I FOR SELECT TO authenticated
      USING (organization_id = (SELECT public.my_org_id()) OR person_id = (SELECT auth.uid()))',
      t || '_own_spaces', t);
  END LOOP;
END $$;

DROP POLICY IF EXISTS "mission_approvals_read" ON public.mission_approvals;
CREATE POLICY "mission_approvals_read" ON public.mission_approvals
  FOR SELECT TO authenticated USING (organization_id = (SELECT public.my_org_id()));

-- An alert belongs to one person.
ALTER TABLE public.alerts ALTER COLUMN user_id SET NOT NULL;
GRANT SELECT, INSERT, DELETE, UPDATE (is_read, status) ON public.alerts TO authenticated;
DROP POLICY IF EXISTS "alerts_org_isolation" ON public.alerts;
DROP POLICY IF EXISTS "alerts_own" ON public.alerts;
CREATE POLICY "alerts_own" ON public.alerts FOR ALL TO authenticated
  USING (user_id = (SELECT auth.uid())
    AND (organization_id IS NULL OR organization_id = (SELECT public.my_org_id())))
  WITH CHECK (user_id = (SELECT auth.uid())
    AND (organization_id IS NULL OR organization_id = (SELECT public.my_org_id()))
    AND (mission_id IS NULL OR EXISTS (SELECT 1 FROM public.missions m WHERE m.id = mission_id)));

-- ── Helpers, not open to the apps ────────────────────────────────────────────
-- What a person can fill in, for each kind of record.
CREATE OR REPLACE FUNCTION public.record_fields(tbl TEXT)
RETURNS TEXT[] LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
  RETURN CASE tbl
    WHEN 'missions' THEN ARRAY['title', 'date', 'time_str', 'location', 'latitude', 'longitude',
      'environment', 'objective', 'aircraft_id', 'cancelled', 'advisory_notes', 'crew', 'documents',
      'hira', 'area_of_operation', 'wind_speed', 'visibility', 'weather_forecast', 'airspace_class',
      'notams', 'airspace_restrictions', 'mission_objectives', 'contingency_plan',
      'coverage_area_geojson']
    WHEN 'aircraft' THEN ARRAY['name', 'type', 'model', 'serial_number', 'mtow', 'status',
      'batteries_needed', 'photo_path', 'archived']
    WHEN 'equipment' THEN ARRAY['equipment_code', 'name', 'type', 'serial_number', 'model',
      'manufacturer', 'description', 'battery_type', 'capacity_mah', 'condition', 'quantity',
      'storage_location', 'purchase_date', 'notes', 'photo_path', 'archived']
    WHEN 'battery_logs' THEN ARRAY['aircraft_id', 'mission_id', 'equipment_id', 'battery_id',
      'battery_type', 'log_date', 'charge_cycles', 'cell_voltages', 'voltage_before',
      'voltage_after', 'charge_time_min', 'status', 'remarks']
    WHEN 'maintenance_logs' THEN ARRAY['aircraft_id', 'mission_id', 'technician_id',
      'maintenance_date', 'maintenance_type', 'description', 'parts_replaced', 'flight_hours',
      'cycle_count', 'next_maintenance_date', 'next_maintenance_hours', 'airworthiness_status',
      'signed_by', 'remarks', 'photo_paths']
    WHEN 'incident_reports' THEN ARRAY['mission_id', 'aircraft_id', 'reporter_id', 'incident_date',
      'incident_time', 'location', 'incident_type', 'severity', 'description',
      'immediate_actions', 'five_whys', 'corrective_actions', 'reported_to_caap',
      'caap_reference', 'photo_paths']
    WHEN 'flight_logs' THEN ARRAY['date_time', 'location', 'latitude', 'longitude', 'altitude_agl',
      'highest_point', 'landing_zone', 'platform_type', 'model', 'mtow', 'payload', 'mission_type',
      'rpic', 'vo', 'tech', 'flights', 'weather_wind', 'weather_visibility', 'weather_cloud',
      'notams', 'anomalies', 'data_geotiff', 'data_photos', 'data_video', 'data_lidar',
      'photo_paths', 'next_maintenance']
  END;
END;
$$;

CREATE OR REPLACE FUNCTION public.is_log(tbl TEXT)
RETURNS BOOLEAN LANGUAGE sql IMMUTABLE AS $$
  SELECT tbl IN ('battery_logs', 'maintenance_logs', 'incident_reports', 'flight_logs')
$$;

-- 0 = can be used. The higher, the more serious.
CREATE OR REPLACE FUNCTION public.grounding(state TEXT)
RETURNS INT LANGUAGE sql IMMUTABLE AS $$
  SELECT COALESCE(array_position(ARRAY['under_maintenance', 'unserviceable', 'retired'], state), 0)
$$;

-- Each document counts as a field of its own, named documents/<id>.
CREATE OR REPLACE FUNCTION public.flatten(data JSONB)
RETURNS JSONB LANGUAGE sql IMMUTABLE AS $$
  SELECT (data - 'documents') || COALESCE((
    SELECT jsonb_object_agg('documents/' || key, value)
    FROM jsonb_each(COALESCE(data->'documents', '{}'))), '{}')
$$;
CREATE OR REPLACE FUNCTION public.unflatten(flat JSONB)
RETURNS JSONB LANGUAGE sql IMMUTABLE AS $$
  SELECT COALESCE((SELECT jsonb_object_agg(key, value) FROM jsonb_each(flat)
      WHERE key NOT LIKE 'documents/%'), '{}')
    || jsonb_build_object('documents', COALESCE((
      SELECT jsonb_object_agg(substr(key, 11), value) FROM jsonb_each(flat)
      WHERE key LIKE 'documents/%' AND value <> 'null'), '{}'))
$$;

-- The fields of b that differ from a. A field that b lacks counts as empty.
CREATE OR REPLACE FUNCTION public.changes_between(a JSONB, b JSONB)
RETURNS JSONB LANGUAGE sql IMMUTABLE AS $$
  SELECT COALESCE(jsonb_object_agg(key, COALESCE(b->key, 'null')), '{}')
  FROM jsonb_object_keys(a || b) key
  WHERE COALESCE(a->key, 'null') <> COALESCE(b->key, 'null')
$$;

-- A place name and its pin belong together.
CREATE OR REPLACE FUNCTION public.field_group(field TEXT)
RETURNS TEXT LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE WHEN field IN ('latitude', 'longitude') THEN 'location' ELSE field END
$$;

-- Compares my changes and theirs, both made to the same base. Gives what can be
-- saved, and the fields that both changed to something different.
CREATE OR REPLACE FUNCTION public.combine(
  base JSONB, mine JSONB, theirs JSONB, OUT picked JSONB, OUT clashes JSONB)
LANGUAGE sql IMMUTABLE AS $$
  WITH fields AS (
    SELECT key, public.field_group(key) AS part,
      COALESCE(base->key, 'null') AS b,
      COALESCE(mine->key, base->key, 'null') AS m,
      COALESCE(theirs->key, base->key, 'null') AS t
    FROM jsonb_object_keys(mine || theirs) key
  ), parts AS (
    SELECT part, bool_or(m <> b) AND bool_or(t <> b) AND bool_or(m <> t) AS clash
    FROM fields GROUP BY part
  )
  SELECT
    COALESCE(jsonb_object_agg(key, m) FILTER (WHERE NOT clash AND m <> b AND m <> t), '{}'),
    COALESCE(jsonb_object_agg(key, jsonb_build_object('base', b, 'mine', m, 'theirs', t))
      FILTER (WHERE clash), '{}')
  FROM fields JOIN parts USING (part)
$$;

CREATE OR REPLACE FUNCTION public.earlier_answer(save UUID)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in first' USING ERRCODE = '42501';
  END IF;
  IF save IS NULL THEN
    RAISE EXCEPTION 'A save needs an id' USING ERRCODE = '22023';
  END IF;
  -- The same save sent twice at the same moment waits here.
  PERFORM pg_advisory_xact_lock(hashtextextended(save::TEXT, 0));
  RETURN (SELECT f.answer FROM finished_saves f WHERE f.save_id = save AND f.user_id = auth.uid());
END;
$$;

CREATE OR REPLACE FUNCTION public.finish_save(save UUID, answer JSONB)
RETURNS JSONB LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  INSERT INTO finished_saves (save_id, user_id, answer) VALUES (save, auth.uid(), answer)
  RETURNING answer
$$;

-- Returns a record of the caller's own spaces, and keeps others from changing it
-- until this is done.
CREATE OR REPLACE FUNCTION public.lock_record(tbl TEXT, rec UUID)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public SET timezone = 'UTC' AS $$
DECLARE
  found JSONB;
BEGIN
  IF record_fields(tbl) IS NULL THEN
    RAISE EXCEPTION 'Unknown kind of record' USING ERRCODE = '22023';
  END IF;
  EXECUTE format('SELECT to_jsonb(r) FROM public.%I r WHERE id = $1
      AND (organization_id = $2 OR person_id = $3) FOR UPDATE', tbl)
    INTO found USING rec, my_org_id(), auth.uid();
  IF found IS NULL THEN
    RAISE EXCEPTION 'This record is not in your spaces' USING ERRCODE = '42501';
  END IF;
  RETURN found;
END;
$$;

CREATE OR REPLACE FUNCTION public.version_data(rec UUID, num INT)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE
  found JSONB;
BEGIN
  SELECT flatten(v.data) INTO found FROM record_versions v WHERE v.record_id = rec AND v.number = num;
  IF found IS NULL THEN
    RAISE EXCEPTION 'This version does not exist' USING ERRCODE = '22023';
  END IF;
  RETURN found;
END;
$$;

-- Checks the names of the fields, and writes the values the way they are stored.
CREATE OR REPLACE FUNCTION public.read_changes(tbl TEXT, changes JSONB)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public SET timezone = 'UTC' AS $$
DECLARE
  stored JSONB;
  field  TEXT;
BEGIN
  IF record_fields(tbl) IS NULL OR jsonb_typeof(changes) IS DISTINCT FROM 'object' THEN
    RAISE EXCEPTION 'Unknown kind of record' USING ERRCODE = '22023';
  END IF;
  SELECT key INTO field FROM jsonb_object_keys(changes) key WHERE key <> ALL (record_fields(tbl)) LIMIT 1;
  IF field IS NOT NULL THEN
    RAISE EXCEPTION 'Unknown field %', field USING ERRCODE = '22023';
  END IF;
  EXECUTE format('SELECT to_jsonb(jsonb_populate_record(NULL::public.%I, $1))', tbl) INTO stored USING changes;
  RETURN flatten(COALESCE((SELECT jsonb_object_agg(key, stored->key) FROM jsonb_object_keys(changes) key), '{}'));
END;
$$;

-- People named in a record belong to its organization. Also keeps the CRP's
-- advice to the CRP.
CREATE OR REPLACE FUNCTION public.check_people(picked JSONB, org UUID, person UUID)
RETURNS VOID LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE
  named UUID;
BEGIN
  IF org IS NOT NULL AND picked ? 'advisory_notes' AND NOT is_crp() THEN
    RAISE EXCEPTION 'Only a CRP can advise' USING ERRCODE = '42501';
  END IF;

  IF picked ? 'crew' AND org IS NOT NULL AND EXISTS (
    SELECT 1 FROM jsonb_array_elements(picked->'crew') c
    LEFT JOIN profiles p ON p.id = (c->>'user_id')::UUID AND p.organization_id = org
    WHERE c->>'role' = 'rpic' AND (p.role IN ('pic', 'crp')) IS NOT TRUE
  ) THEN
    RAISE EXCEPTION 'The RPIC has to be a pilot of the organization' USING ERRCODE = '42501';
  END IF;

  FOR named IN
    SELECT (picked->>'technician_id')::UUID UNION ALL SELECT (picked->>'reporter_id')::UUID
    UNION ALL SELECT (c->>'user_id')::UUID
      FROM jsonb_array_elements(COALESCE(picked->'crew', '[]')) c
  LOOP
    IF named IS NOT NULL AND named IS DISTINCT FROM person AND NOT EXISTS (
      SELECT 1 FROM profiles p WHERE p.id = named AND p.organization_id = org
    ) THEN
      RAISE EXCEPTION 'This person is not in the organization' USING ERRCODE = '42501';
    END IF;
  END LOOP;
END;
$$;

-- Saves the picked values and returns the new version number.
CREATE OR REPLACE FUNCTION public.write_fields(tbl TEXT, rec UUID, latest JSONB, picked JSONB)
RETURNS INT LANGUAGE plpgsql SECURITY DEFINER SET search_path = public SET timezone = 'UTC' AS $$
DECLARE
  columns TEXT;
  num     INT;
BEGIN
  SELECT string_agg(quote_ident(f), ', ') INTO columns FROM unnest(record_fields(tbl)) f;
  EXECUTE format('UPDATE public.%1$I SET (version, %2$s) =
      (SELECT %1$I.version + 1, %2$s FROM jsonb_populate_record(NULL::public.%1$I, $1))
      WHERE id = $2 RETURNING version', tbl,
      columns)
    INTO num USING unflatten(latest || picked), rec;
  RETURN num;
END;
$$;

-- Adds the record as it is now to the history, or the values that were set aside.
-- "more" may hold base_number, restored_from, combined, clears_approval and reason.
CREATE OR REPLACE FUNCTION public.log_version(
  tbl TEXT, rec UUID, act TEXT, fields TEXT[], dev TEXT, made TIMESTAMPTZ,
  more JSONB DEFAULT '{}', aside JSONB DEFAULT NULL)
RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER SET search_path = public SET timezone = 'UTC' AS $$
DECLARE
  current JSONB;
BEGIN
  EXECUTE format('SELECT to_jsonb(r) FROM public.%I r WHERE id = $1', tbl) INTO current USING rec;
  INSERT INTO record_versions (kind, record_id, number, action, changed, data, base_number,
      restored_from, combined, clears_approval, reason, device, saved_by, saved_by_name, made_at,
      organization_id, person_id)
    SELECT tbl, rec, CASE WHEN aside IS NULL THEN (current->>'version')::INT END, act, fields,
      COALESCE(aside, (SELECT jsonb_object_agg(f, current->f) FROM unnest(record_fields(tbl)) f)),
      (more->>'base_number')::INT, (more->>'restored_from')::INT,
      COALESCE((more->>'combined')::BOOLEAN, FALSE),
      COALESCE((more->>'clears_approval')::BOOLEAN, FALSE), COALESCE(more->>'reason', ''),
      dev, p.id, p.name, LEAST(COALESCE(made, NOW()), NOW()),
      (current->>'organization_id')::UUID, (current->>'person_id')::UUID
    FROM profiles p WHERE p.id = auth.uid();
END;
$$;

-- Tells everyone else who saved after a version that their change was met.
CREATE OR REPLACE FUNCTION public.tell_savers(tbl TEXT, rec UUID, after_version INT, title TEXT, message TEXT)
RETURNS VOID LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  INSERT INTO alerts (type, title, message, user_id, organization_id, mission_id, mission_title)
    SELECT DISTINCT 'notification', tell_savers.title, tell_savers.message, v.saved_by,
      v.organization_id, m.id, m.title
    FROM record_versions v LEFT JOIN missions m ON tbl = 'missions' AND m.id = v.record_id
    WHERE v.record_id = rec AND v.number > after_version AND v.saved_by <> auth.uid()
$$;

-- Counts for each organization and person, and starts again each year.
CREATE OR REPLACE FUNCTION public.next_mission_ref(org UUID, person UUID)
RETURNS TEXT LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  this_year INT := EXTRACT(YEAR FROM NOW() AT TIME ZONE 'Asia/Manila');
  num       INT;
BEGIN
  INSERT INTO mission_numbers AS n (space_id, year, last) VALUES (COALESCE(org, person), this_year, 1)
    ON CONFLICT (space_id, year) DO UPDATE SET last = n.last + 1
    RETURNING n.last INTO num;
  RETURN COALESCE((SELECT o.mission_prefix FROM organizations o WHERE o.id = org), 'UAS')
    || '-' || this_year || '-' || lpad(num::TEXT, GREATEST(3, length(num::TEXT)), '0');
END;
$$;

CREATE OR REPLACE FUNCTION public.require_author(tbl TEXT, log JSONB)
RETURNS VOID LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF log->>'voided_at' IS NOT NULL THEN
    RAISE EXCEPTION 'This log was voided' USING ERRCODE = '42501';
  END IF;
  IF (log->>'version')::INT = 0 THEN
    RAISE EXCEPTION 'This log is still open' USING ERRCODE = '42501';
  END IF;
  IF (log->>'created_by')::UUID IS DISTINCT FROM auth.uid()
      AND NOT (log->>'organization_id' IS NOT NULL AND is_crp()) THEN
    RAISE EXCEPTION 'Only its author or a CRP can change this log' USING ERRCODE = '42501';
  END IF;
END;
$$;

-- ── What the apps call ───────────────────────────────────────────────────────
-- Adds a record (without base_version, in the organization or person "space"), or
-- saves changes that started from base_version. "changes" holds fields and their
-- new values. Documents go under their id, and null removes one.
--
-- Answers one of:
--   {status: saved, version, changed, combined, kept_grounded}
--   {status: conflict, version, fields: {field: {base, mine, theirs}}}
--       Nothing was saved, except a grounding. Save again from "version" with the
--       values that were picked, and the others in set_aside.
--   {status: locked, version}
--       The flight had started. The change is kept in the history.
CREATE OR REPLACE FUNCTION public.save_record(
  kind TEXT, record_id UUID, base_version INT, changes JSONB, save_id UUID, device TEXT,
  space UUID DEFAULT NULL, reason TEXT DEFAULT '', set_aside JSONB DEFAULT '{}',
  made_at TIMESTAMPTZ DEFAULT NOW())
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public SET timezone = 'UTC' AS $$
DECLARE
  done     JSONB := earlier_answer(save_id);
  mine     JSONB;
  current  JSONB;
  org      UUID;
  person   UUID;
  num      INT;
  base     JSONB;
  latest   JSONB;
  together RECORD;
  state    TEXT;              -- the field that holds a grounding
  grounded JSONB := '{}';
  kept     BOOLEAN := FALSE;
  combined BOOLEAN;
  clears   BOOLEAN;
BEGIN
  IF done IS NOT NULL THEN
    RETURN done;
  END IF;
  mine := read_changes(kind, changes);

  -- A new record
  IF base_version IS NULL THEN
    IF space = my_org_id() THEN
      org := space;
    ELSIF space = auth.uid() THEN
      person := space;
    ELSE
      RAISE EXCEPTION 'This is not one of your spaces' USING ERRCODE = '42501';
    END IF;
    IF kind = 'flight_logs' THEN
      RAISE EXCEPTION 'A flight log is written during its flight' USING ERRCODE = '42501';
    END IF;
    PERFORM check_people(mine, org, person);
    current := unflatten(mine) || jsonb_build_object('id', record_id, 'version', 1,
      'organization_id', org, 'person_id', person, 'created_by', auth.uid());
    IF kind = 'missions' THEN
      current := current || jsonb_build_object('mission_ref', next_mission_ref(org, person));
    ELSE
      current := current - 'documents';
    END IF;
    EXECUTE (SELECT format('INSERT INTO public.%1$I (%2$s)
        SELECT %2$s FROM jsonb_populate_record(NULL::public.%1$I, $1)',
        kind, string_agg(quote_ident(key), ', ')) FROM jsonb_object_keys(current) key)
      USING current;
    PERFORM log_version(kind, record_id, 'created', ARRAY(SELECT jsonb_object_keys(mine)), device, made_at);
    RETURN finish_save(save_id, jsonb_build_object('status', 'saved', 'version', 1,
      'mission_ref', current->'mission_ref'));
  END IF;

  current := lock_record(kind, record_id);
  org := current->>'organization_id';
  person := current->>'person_id';
  num := current->>'version';
  IF is_log(kind) THEN
    PERFORM require_author(kind, current);
    IF btrim(COALESCE(reason, '')) = '' THEN
      RAISE EXCEPTION 'A correction needs a reason' USING ERRCODE = '23514';
    END IF;
  END IF;
  base := version_data(record_id, base_version);
  latest := version_data(record_id, num);
  mine := changes_between(base, base || mine);

  IF kind = 'missions' AND current->>'started_at' IS NOT NULL THEN
    mine := changes_between(latest, latest || mine);
    IF mine <> '{}' THEN
      PERFORM log_version(kind, record_id, 'set_aside', ARRAY(SELECT jsonb_object_keys(mine)), device,
        made_at, jsonb_build_object('base_number', base_version, 'reason', 'locked'), mine);
    END IF;
    RETURN finish_save(save_id, jsonb_build_object('status', 'locked', 'version', num));
  END IF;

  -- A grounding always gets through. Returning to service does not undo a
  -- grounding that came after the version this person started from.
  state := CASE kind WHEN 'aircraft' THEN 'status' WHEN 'equipment' THEN 'condition' END;
  IF mine ? state THEN
    IF grounding(mine->>state) >= grounding(latest->>state) THEN
      grounded := changes_between(latest, latest || jsonb_build_object(state, mine->state));
      mine := mine - state;
    ELSIF EXISTS (SELECT 1 FROM record_versions v
        WHERE v.record_id = save_record.record_id AND v.number > base_version
          AND state = ANY (v.changed) AND grounding(v.data->>state) > 0) THEN
      kept := TRUE;
      mine := mine - state;
    END IF;
  END IF;

  SELECT * INTO together FROM combine(base, mine, changes_between(base, latest));
  IF together.clashes <> '{}' THEN
    IF grounded <> '{}' THEN
      num := write_fields(kind, record_id, latest, grounded);
      PERFORM log_version(kind, record_id, 'changed', ARRAY[state], device, made_at,
        jsonb_build_object('base_number', base_version, 'combined', TRUE));
    END IF;
    RETURN jsonb_build_object('status', 'conflict', 'version', num, 'fields', together.clashes);
  END IF;

  IF set_aside <> '{}' THEN
    PERFORM log_version(kind, record_id, 'set_aside', ARRAY(SELECT jsonb_object_keys(read_changes(kind, set_aside))),
      device, made_at, jsonb_build_object('base_number', base_version, 'reason', 'not picked'), set_aside);
  END IF;

  mine := together.picked || grounded;
  combined := base <> latest AND mine <> '{}';
  IF mine <> '{}' THEN
    PERFORM check_people(mine, org, person);
    clears := kind = 'missions' AND (combined OR mine ? 'hira');
    num := write_fields(kind, record_id, latest, mine);
    IF clears THEN
      UPDATE missions m SET approval = '' WHERE m.id = record_id;
    END IF;
    PERFORM log_version(kind, record_id, CASE WHEN is_log(kind) THEN 'corrected' ELSE 'changed' END,
      ARRAY(SELECT jsonb_object_keys(mine)), device, made_at, jsonb_build_object(
        'base_number', base_version, 'combined', combined, 'clears_approval', clears, 'reason', reason));
    IF combined THEN
      PERFORM tell_savers(kind, record_id, base_version, 'Changes combined',
        'Someone else changed the same record, and both changes were kept.');
    END IF;
  END IF;
  RETURN finish_save(save_id, jsonb_build_object('status', 'saved', 'version', num,
    'changed', ARRAY(SELECT jsonb_object_keys(mine)), 'combined', combined, 'kept_grounded', kept));
END;
$$;

-- Brings back an earlier version of a mission, aircraft or equipment as a new
-- one. A grounding stays, and so does advice that only a CRP can change.
-- Answers {status: saved, version}, {status: changed, version} when there is a
-- newer version than base_version, or {status: locked, version}.
CREATE OR REPLACE FUNCTION public.restore_version(
  kind TEXT, record_id UUID, number INT, base_version INT, save_id UUID, device TEXT)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public SET timezone = 'UTC' AS $$
DECLARE
  done    JSONB := earlier_answer(save_id);
  current JSONB;
  num     INT;
  latest  JSONB;
  picked  JSONB;
  clears  BOOLEAN;
BEGIN
  IF done IS NOT NULL THEN
    RETURN done;
  END IF;
  current := lock_record(kind, record_id);
  num := current->>'version';
  IF is_log(kind) THEN
    RAISE EXCEPTION 'A log is corrected instead' USING ERRCODE = '42501';
  END IF;
  IF current->>'started_at' IS NOT NULL THEN
    RETURN jsonb_build_object('status', 'locked', 'version', num);
  END IF;
  IF num <> base_version THEN
    RETURN jsonb_build_object('status', 'changed', 'version', num);
  END IF;

  latest := version_data(record_id, num);
  picked := changes_between(latest, version_data(record_id, number));
  IF kind <> 'missions' THEN
    picked := picked - 'status' - 'condition';
  ELSIF current->>'organization_id' IS NOT NULL AND NOT is_crp() THEN
    picked := picked - 'advisory_notes';
  END IF;
  IF picked <> '{}' THEN
    PERFORM check_people(picked, (current->>'organization_id')::UUID, (current->>'person_id')::UUID);
    clears := kind = 'missions' AND picked ? 'hira';
    num := write_fields(kind, record_id, latest, picked);
    IF clears THEN
      UPDATE missions m SET approval = '' WHERE m.id = record_id;
    END IF;
    PERFORM log_version(kind, record_id, 'restored', ARRAY(SELECT jsonb_object_keys(picked)), device, NOW(),
      jsonb_build_object('base_number', base_version, 'restored_from', number, 'clears_approval', clears));
  END IF;
  RETURN finish_save(save_id, jsonb_build_object('status', 'saved', 'version', num));
END;
$$;

-- For a log that should never have existed. It stays visible.
CREATE OR REPLACE FUNCTION public.void_log(
  kind TEXT, record_id UUID, reason TEXT, save_id UUID, device TEXT)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  done    JSONB := earlier_answer(save_id);
  current JSONB;
  num     INT;
BEGIN
  IF done IS NOT NULL THEN
    RETURN done;
  END IF;
  current := lock_record(kind, record_id);
  IF NOT is_log(kind) THEN
    RAISE EXCEPTION 'Only logs and incidents can be voided' USING ERRCODE = '42501';
  END IF;
  PERFORM require_author(kind, current);
  IF btrim(COALESCE(reason, '')) = '' THEN
    RAISE EXCEPTION 'Voiding needs a reason' USING ERRCODE = '23514';
  END IF;
  EXECUTE format('UPDATE public.%I SET version = version + 1, voided_at = NOW(), voided_by = $1,
      void_reason = $2 WHERE id = $3 RETURNING version', kind)
    INTO num USING auth.uid(), btrim(reason), record_id;
  PERFORM log_version(kind, record_id, 'voided', '{}', device, NOW(), jsonb_build_object('reason', btrim(reason)));
  RETURN finish_save(save_id, jsonb_build_object('status', 'voided', 'version', num));
END;
$$;

-- Approves or rejects a high-risk mission, as seen in "version".
-- Answers {status: decided}, or {status: changed, version} when there is a newer one.
CREATE OR REPLACE FUNCTION public.decide_mission(
  mission_id UUID, version INT, approve BOOLEAN, notes TEXT DEFAULT '')
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  current JSONB := lock_record('missions', mission_id);
  verdict TEXT := CASE WHEN approve THEN 'approved' ELSE 'rejected' END;
BEGIN
  IF current->>'organization_id' IS NULL OR NOT is_crp() THEN
    RAISE EXCEPTION 'Only a CRP can decide on a mission' USING ERRCODE = '42501';
  END IF;
  IF current->>'status' <> 'planning' OR (current->>'risk')::INT < approval_from() THEN
    RAISE EXCEPTION 'This mission does not wait for a decision' USING ERRCODE = '42501';
  END IF;
  IF (current->>'version')::INT <> version THEN
    RETURN jsonb_build_object('status', 'changed', 'version', current->'version');
  END IF;
  INSERT INTO mission_approvals (mission_id, version, decision, notes, decided_by, decided_by_name, organization_id)
    SELECT decide_mission.mission_id, decide_mission.version, verdict, COALESCE(decide_mission.notes, ''),
      p.id, p.name, p.organization_id
    FROM profiles p WHERE p.id = auth.uid();
  UPDATE missions m SET approval = verdict WHERE m.id = decide_mission.mission_id;
  RETURN jsonb_build_object('status', 'decided');
END;
$$;

-- ── Which functions the apps may call ────────────────────────────────────────
REVOKE EXECUTE ON FUNCTION
  public.approval_from(), public.hira_ok(JSONB), public.hira_risk(JSONB), public.crew_ok(JSONB),
  public.documents_ok(JSONB), public.record_fields(TEXT), public.is_log(TEXT), public.grounding(TEXT),
  public.flatten(JSONB), public.unflatten(JSONB), public.changes_between(JSONB, JSONB),
  public.field_group(TEXT), public.combine(JSONB, JSONB, JSONB), public.earlier_answer(UUID),
  public.finish_save(UUID, JSONB), public.lock_record(TEXT, UUID), public.version_data(UUID, INT),
  public.read_changes(TEXT, JSONB), public.check_people(JSONB, UUID, UUID),
  public.write_fields(TEXT, UUID, JSONB, JSONB),
  public.log_version(TEXT, UUID, TEXT, TEXT[], TEXT, TIMESTAMPTZ, JSONB, JSONB),
  public.tell_savers(TEXT, UUID, INT, TEXT, TEXT), public.next_mission_ref(UUID, UUID),
  public.require_author(TEXT, JSONB),
  public.save_record(TEXT, UUID, INT, JSONB, UUID, TEXT, UUID, TEXT, JSONB, TIMESTAMPTZ),
  public.restore_version(TEXT, UUID, INT, INT, UUID, TEXT),
  public.void_log(TEXT, UUID, TEXT, UUID, TEXT),
  public.decide_mission(UUID, INT, BOOLEAN, TEXT)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION
  public.save_record(TEXT, UUID, INT, JSONB, UUID, TEXT, UUID, TEXT, JSONB, TIMESTAMPTZ),
  public.restore_version(TEXT, UUID, INT, INT, UUID, TEXT),
  public.void_log(TEXT, UUID, TEXT, UUID, TEXT),
  public.decide_mission(UUID, INT, BOOLEAN, TEXT)
  TO authenticated;
