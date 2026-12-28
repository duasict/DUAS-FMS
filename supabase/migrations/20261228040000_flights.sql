-- Flights and their records.
--   * the plan locks when the flight starts, and the flight keeps the version it
--     was flown with
--   * a high-risk mission of an organization only starts with an approval
--   * checklists, Fit-to-Fly and the flight log are filled in by the RPIC, until
--     the mission is completed
--   * a CRP can enter a flight later, when a phone was lost. That is marked
-- Safe to run more than once.

-- ── Who fills in a flight ────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.can_record_flight(mission UUID)
RETURNS BOOLEAN LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (
    SELECT 1 FROM missions m
    WHERE m.id = mission AND m.status IN ('planning', 'in_progress')
      AND (m.person_id = auth.uid() OR (m.organization_id = my_org_id()
        AND (m.late_entry_by = auth.uid()
          OR m.crew @> jsonb_build_array(jsonb_build_object('role', 'rpic', 'user_id', auth.uid())))))
  )
$$;

-- When each checklist was started and completed.
CREATE TABLE IF NOT EXISTS public.checklist_times (
  mission_id      UUID NOT NULL REFERENCES public.missions(id) ON DELETE CASCADE,
  checklist_type  TEXT NOT NULL
                    CHECK (checklist_type IN ('equipment', 'fit_to_fly', 'preflight', 'inflight', 'postflight')),
  started_at      TIMESTAMPTZ,
  completed_at    TIMESTAMPTZ,
  organization_id UUID REFERENCES public.organizations(id),
  person_id       UUID REFERENCES public.profiles(id) ON DELETE CASCADE,
  PRIMARY KEY (mission_id, checklist_type),
  CONSTRAINT checklist_times_one_space CHECK (num_nonnulls(organization_id, person_id) = 1)
);
DROP TRIGGER IF EXISTS trg_checklist_times_guard_space ON public.checklist_times;
CREATE TRIGGER trg_checklist_times_guard_space BEFORE INSERT OR UPDATE ON public.checklist_times
  FOR EACH ROW EXECUTE FUNCTION public.guard_space();

-- One answer to each question, and one record of each flight.
CREATE UNIQUE INDEX IF NOT EXISTS checklist_items_one_answer
  ON public.checklist_items(mission_id, checklist_type, item_type, section, item_index);
CREATE UNIQUE INDEX IF NOT EXISTS mission_flights_one_each
  ON public.mission_flights(mission_id, flight_num);

DO $$
DECLARE
  t TEXT;
  c TEXT;
BEGIN
  FOREACH t IN ARRAY ARRAY['checklist_items', 'checklist_times', 'fit_to_fly_records',
      'fit_to_fly_batteries', 'mission_equipment', 'mission_flights', 'flight_logs'] LOOP
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', t);
    EXECUTE format('REVOKE ALL ON public.%I FROM anon, authenticated', t);
    EXECUTE format('GRANT SELECT, INSERT, UPDATE, DELETE ON public.%I TO authenticated', t);
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', t || '_own_spaces', t);
    EXECUTE format('CREATE POLICY %I ON public.%I FOR SELECT TO authenticated
      USING (organization_id = (SELECT public.my_org_id()) OR person_id = (SELECT auth.uid()))',
      t || '_own_spaces', t);
    FOREACH c IN ARRAY ARRAY['INSERT', 'UPDATE', 'DELETE'] LOOP
      EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', t || '_rpic_' || lower(c), t);
      EXECUTE format('CREATE POLICY %I ON public.%I FOR %s TO authenticated %s %s',
        t || '_rpic_' || lower(c), t, c,
        CASE WHEN c <> 'INSERT' THEN 'USING (public.can_record_flight(mission_id))' ELSE '' END,
        CASE WHEN c <> 'DELETE' THEN 'WITH CHECK (public.can_record_flight(mission_id))' ELSE '' END);
    END LOOP;
  END LOOP;
END $$;

-- The app writes the open flight log itself, but not who wrote it or its version.
CREATE OR REPLACE FUNCTION public.guard_flight_log()
RETURNS TRIGGER LANGUAGE plpgsql SET search_path = public AS $$
BEGIN
  IF current_user NOT IN ('authenticated', 'anon') THEN
    RETURN NEW;
  END IF;
  NEW.version := 0;
  NEW.voided_at := NULL;
  NEW.voided_by := NULL;
  NEW.void_reason := '';
  NEW.created_by := CASE WHEN TG_OP = 'INSERT' THEN auth.uid() ELSE OLD.created_by END;
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS trg_flight_logs_guard ON public.flight_logs;
CREATE TRIGGER trg_flight_logs_guard BEFORE INSERT OR UPDATE ON public.flight_logs
  FOR EACH ROW EXECUTE FUNCTION public.guard_flight_log();

-- ── Helpers, not open to the apps ────────────────────────────────────────────
-- Whether the CRP's approval covers this version. A decision that came in after
-- the flight started does not undo the one the crew flew with.
CREATE OR REPLACE FUNCTION public.is_approved(mission UUID, num INT, at TIMESTAMPTZ)
RETURNS BOOLEAN LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  WITH valid AS (
    SELECT a.id, a.decision, a.decided_at FROM mission_approvals a
    WHERE a.mission_id = mission AND a.version <= num AND NOT EXISTS (
      SELECT 1 FROM record_versions v WHERE v.record_id = mission
        AND v.number > a.version AND v.number <= num AND v.clears_approval)
  )
  SELECT COALESCE((SELECT decision = 'approved' FROM valid ORDER BY id DESC LIMIT 1), FALSE)
    OR COALESCE((SELECT decision = 'approved' FROM valid WHERE decided_at <= at ORDER BY id DESC LIMIT 1), FALSE)
$$;

-- Starts the flight with base_version plus the changes the crew flew with. Newer
-- versions stay in the history.
CREATE OR REPLACE FUNCTION public.begin_flight(
  mission UUID, base_version INT, changes JSONB, started TIMESTAMPTZ, save UUID, dev TEXT,
  offline_approval JSONB, late BOOLEAN)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public SET timezone = 'UTC' AS $$
DECLARE
  current JSONB := lock_record('missions', mission);
  org     UUID := current->>'organization_id';
  num     INT := current->>'version';
  base    JSONB := version_data(mission, base_version);
  latest  JSONB := version_data(mission, num);
  mine    JSONB := changes_between(base, base || read_changes('missions', changes));
  flown   JSONB := base || mine;
  picked  JSONB;
  verdict TEXT := '';
  crp     UUID;
BEGIN
  started := LEAST(COALESCE(started, NOW()), NOW());
  IF (flown->>'cancelled')::BOOLEAN THEN
    RAISE EXCEPTION 'This mission was cancelled' USING ERRCODE = '42501';
  END IF;
  PERFORM check_people(mine, org, (current->>'person_id')::UUID);
  IF org IS NOT NULL AND NOT late AND NOT flown->'crew'
      @> jsonb_build_array(jsonb_build_object('role', 'rpic', 'user_id', auth.uid())) THEN
    RAISE EXCEPTION 'Only the RPIC can start the flight' USING ERRCODE = '42501';
  END IF;

  IF NOT hira_ok(flown->'hira') THEN
    RAISE EXCEPTION 'The HIRA is not complete' USING ERRCODE = '23514';
  END IF;
  IF org IS NOT NULL AND hira_risk(flown->'hira') >= approval_from() THEN
    IF NOT mine ? 'hira' AND is_approved(mission, base_version, started) THEN
      verdict := 'approved';
    ELSIF offline_approval IS NOT NULL THEN
      SELECT p.id INTO crp FROM profiles p
        WHERE p.id = (offline_approval->>'crp_id')::UUID AND p.organization_id = org AND p.role = 'crp';
      IF crp IS NULL THEN
        RAISE EXCEPTION 'The approval is not from a CRP of the organization' USING ERRCODE = '42501';
      END IF;
      verdict := 'approved_offline';
    ELSE
      RAISE EXCEPTION 'This mission needs the approval of a CRP' USING ERRCODE = '42501';
    END IF;
  END IF;

  picked := changes_between(latest, flown);
  IF picked <> '{}' THEN
    num := write_fields('missions', mission, latest, picked);
    PERFORM log_version('missions', mission, 'flown', ARRAY(SELECT jsonb_object_keys(picked)), dev, started,
      jsonb_build_object('base_number', base_version));
    PERFORM tell_savers('missions', mission, base_version, 'Already flown',
      'The flight started before your change arrived. It is kept in the history.');
  END IF;
  UPDATE missions m SET started_at = started, flown_version = num, approval = verdict,
      late_entry_by = CASE WHEN late THEN auth.uid() END
    WHERE m.id = mission;
  IF verdict = 'approved_offline' THEN
    INSERT INTO mission_approvals (mission_id, version, decision, notes, decided_by, decided_by_name,
        decided_at, organization_id)
      SELECT mission, num, verdict, COALESCE(offline_approval->>'notes', ''), p.id, p.name,
        LEAST(COALESCE((offline_approval->>'approved_at')::TIMESTAMPTZ, started), NOW()), org
      FROM profiles p WHERE p.id = crp;
  END IF;
  RETURN finish_save(save, jsonb_build_object('status', 'started', 'version', num));
END;
$$;

-- ── What the apps call ───────────────────────────────────────────────────────
-- For the RPIC. "offline_approval" is {crp_id, approved_at, notes} when the CRP
-- approved phone to phone.
-- Answers {status: started, version} or {status: already_started, version}.
CREATE OR REPLACE FUNCTION public.start_flight(
  mission_id UUID, base_version INT, changes JSONB, started_at TIMESTAMPTZ, save_id UUID,
  device TEXT, offline_approval JSONB DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  done    JSONB := earlier_answer(save_id);
  current JSONB;
BEGIN
  IF done IS NOT NULL THEN
    RETURN done;
  END IF;
  current := lock_record('missions', mission_id);
  IF current->>'started_at' IS NOT NULL THEN
    RETURN jsonb_build_object('status', 'already_started', 'version', current->'flown_version');
  END IF;
  RETURN begin_flight(mission_id, base_version, changes, started_at, save_id, device, offline_approval, FALSE);
END;
$$;

-- For a CRP, on the web, when the phone with the records was lost. Starts the
-- flight if needed, and lets the CRP fill in its records.
CREATE OR REPLACE FUNCTION public.enter_flight_later(
  mission_id UUID, base_version INT, started_at TIMESTAMPTZ, save_id UUID)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  done    JSONB := earlier_answer(save_id);
  current JSONB;
BEGIN
  IF done IS NOT NULL THEN
    RETURN done;
  END IF;
  current := lock_record('missions', mission_id);
  IF current->>'organization_id' IS NULL OR NOT is_crp() OR current->>'completed_at' IS NOT NULL THEN
    RAISE EXCEPTION 'Only a CRP can enter a flight later, until it is completed' USING ERRCODE = '42501';
  END IF;
  IF current->>'started_at' IS NULL THEN
    RETURN begin_flight(mission_id, base_version, '{}', started_at, save_id, 'web', NULL, TRUE);
  END IF;
  UPDATE missions m SET late_entry_by = auth.uid() WHERE m.id = mission_id;
  RETURN finish_save(save_id, jsonb_build_object('status', 'started', 'version', current->'flown_version'));
END;
$$;

-- Closes the records of a flight. From then on the log is corrected instead.
CREATE OR REPLACE FUNCTION public.complete_flight(mission_id UUID, completed_at TIMESTAMPTZ, device TEXT)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  current JSONB := lock_record('missions', mission_id);
  log     UUID;
BEGIN
  IF current->>'completed_at' IS NOT NULL THEN
    RETURN jsonb_build_object('status', 'completed');
  END IF;
  IF current->>'started_at' IS NULL OR NOT can_record_flight(mission_id) THEN
    RAISE EXCEPTION 'Only the RPIC can complete a flight that started' USING ERRCODE = '42501';
  END IF;
  UPDATE flight_logs l SET version = 1 WHERE l.mission_id = complete_flight.mission_id RETURNING l.id INTO log;
  IF log IS NULL THEN
    RAISE EXCEPTION 'The flight log is missing' USING ERRCODE = '23514';
  END IF;
  PERFORM log_version('flight_logs', log, 'created', '{}', device, complete_flight.completed_at);
  UPDATE missions m SET completed_at = GREATEST(m.started_at, LEAST(COALESCE(complete_flight.completed_at, NOW()), NOW()))
    WHERE m.id = complete_flight.mission_id;
  RETURN jsonb_build_object('status', 'completed');
END;
$$;

-- The CRP who approved phone to phone confirms it, or says it was not given. Any
-- CRP can, once that person no longer is one.
CREATE OR REPLACE FUNCTION public.confirm_offline_approval(mission_id UUID, confirm BOOLEAN, notes TEXT DEFAULT '')
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  current JSONB := lock_record('missions', mission_id);
  org     UUID := current->>'organization_id';
  verdict TEXT := CASE WHEN confirm THEN 'approved' ELSE 'rejected' END;
  named   UUID;
BEGIN
  IF current->>'approval' <> 'approved_offline' THEN
    RAISE EXCEPTION 'There is no approval to confirm' USING ERRCODE = '42501';
  END IF;
  SELECT a.decided_by INTO named FROM mission_approvals a
    WHERE a.mission_id = confirm_offline_approval.mission_id AND a.decision = 'approved_offline'
    ORDER BY a.id DESC LIMIT 1;
  IF NOT is_crp() OR (named IS DISTINCT FROM auth.uid() AND EXISTS (
      SELECT 1 FROM profiles p WHERE p.id = named AND p.organization_id = org AND p.role = 'crp')) THEN
    RAISE EXCEPTION 'Only the CRP who approved can confirm it' USING ERRCODE = '42501';
  END IF;
  INSERT INTO mission_approvals (mission_id, version, decision, notes, decided_by, decided_by_name, organization_id)
    SELECT confirm_offline_approval.mission_id, (current->>'flown_version')::INT, verdict,
      COALESCE(confirm_offline_approval.notes, ''), p.id, p.name, org
    FROM profiles p WHERE p.id = auth.uid();
  UPDATE missions m SET approval = verdict WHERE m.id = confirm_offline_approval.mission_id;
  RETURN jsonb_build_object('status', 'decided');
END;
$$;

-- ── Which functions the apps may call ────────────────────────────────────────
REVOKE EXECUTE ON FUNCTION
  public.can_record_flight(UUID),
  public.guard_flight_log(),
  public.is_approved(UUID, INT, TIMESTAMPTZ),
  public.begin_flight(UUID, INT, JSONB, TIMESTAMPTZ, UUID, TEXT, JSONB, BOOLEAN),
  public.start_flight(UUID, INT, JSONB, TIMESTAMPTZ, UUID, TEXT, JSONB),
  public.enter_flight_later(UUID, INT, TIMESTAMPTZ, UUID),
  public.complete_flight(UUID, TIMESTAMPTZ, TEXT),
  public.confirm_offline_approval(UUID, BOOLEAN, TEXT)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION
  public.can_record_flight(UUID),
  public.start_flight(UUID, INT, JSONB, TIMESTAMPTZ, UUID, TEXT, JSONB),
  public.enter_flight_later(UUID, INT, TIMESTAMPTZ, UUID),
  public.complete_flight(UUID, TIMESTAMPTZ, TEXT),
  public.confirm_offline_approval(UUID, BOOLEAN, TEXT)
  TO authenticated;
