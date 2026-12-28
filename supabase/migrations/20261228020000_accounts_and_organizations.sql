-- Accounts and organizations.
--   * every account has a personal space that only that person can open, and can
--     be in one organization at a time
--   * an organization has one owner, who is always a CRP too. Only the owner
--     makes or removes CRPs, and can transfer ownership
--   * joining takes a short code and the approval of a CRP
--   * who joined, left and changed role is kept
--   * records and files of two spaces never mix
-- Membership only changes through the functions below.
-- Safe to run more than once.

-- ── Organizations ────────────────────────────────────────────────────────────
ALTER TABLE public.organizations
  ADD COLUMN IF NOT EXISTS owner_id UUID REFERENCES public.profiles(id);
UPDATE public.organizations o SET owner_id = (
  SELECT p.id FROM public.profiles p
  WHERE p.organization_id = o.id AND p.role = 'crp'
  ORDER BY p.created_at LIMIT 1
) WHERE owner_id IS NULL;
ALTER TABLE public.organizations ALTER COLUMN owner_id SET NOT NULL;
CREATE INDEX IF NOT EXISTS idx_organizations_owner ON public.organizations(owner_id);

-- Replaced by join_codes, and by the personal space that everyone has.
ALTER TABLE public.organizations DROP COLUMN IF EXISTS code;
ALTER TABLE public.profiles DROP COLUMN IF EXISTS account_type;

CREATE TABLE IF NOT EXISTS public.join_codes (
  organization_id UUID PRIMARY KEY REFERENCES public.organizations(id) ON DELETE CASCADE,
  code            TEXT NOT NULL UNIQUE,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
COMMENT ON TABLE public.join_codes IS 'The one active code of each organization, such as ABCD-2345.';

CREATE TABLE IF NOT EXISTS public.join_guesses (
  id         BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id    UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  guessed_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
COMMENT ON TABLE public.join_guesses IS 'Wrong join codes of the last 15 minutes. Five block further tries.';
CREATE INDEX IF NOT EXISTS idx_join_guesses_user ON public.join_guesses(user_id, guessed_at);

CREATE TABLE IF NOT EXISTS public.join_requests (
  id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id   UUID NOT NULL REFERENCES public.organizations(id) ON DELETE CASCADE,
  user_id           UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  -- Copied, because neither side can open the other's record yet.
  organization_name TEXT NOT NULL,
  person_name       TEXT NOT NULL,
  person_email      TEXT NOT NULL,
  status            TEXT NOT NULL DEFAULT 'pending'
                      CHECK (status IN ('pending', 'approved', 'rejected', 'withdrawn')),
  created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  decided_at        TIMESTAMPTZ
);
CREATE UNIQUE INDEX IF NOT EXISTS join_requests_one_pending
  ON public.join_requests(user_id) WHERE status = 'pending';
CREATE INDEX IF NOT EXISTS idx_join_requests_org ON public.join_requests(organization_id, status);

CREATE TABLE IF NOT EXISTS public.membership_history (
  id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  organization_id UUID NOT NULL REFERENCES public.organizations(id),
  event           TEXT NOT NULL
                    CHECK (event IN ('founded', 'requested', 'withdrawn', 'approved', 'rejected',
                                     'role_changed', 'ownership_transferred', 'removed', 'left',
                                     'code_changed')),
  -- Who it is about, and who did it. The names are kept as they were then.
  user_id         UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  person_name     TEXT NOT NULL DEFAULT '',
  actor_id        UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  actor_name      TEXT NOT NULL DEFAULT '',
  old_role        TEXT,
  new_role        TEXT,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
COMMENT ON TABLE public.membership_history IS 'Only ever added to, by the functions that change membership.';
CREATE INDEX IF NOT EXISTS idx_membership_history_org ON public.membership_history(organization_id, id);

-- ── Who can read and change these ────────────────────────────────────────────
ALTER TABLE public.join_codes         ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.join_guesses       ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.join_requests      ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.membership_history ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.organizations, public.join_codes, public.join_guesses,
  public.join_requests, public.membership_history FROM anon, authenticated;
GRANT SELECT ON public.organizations, public.join_codes, public.join_requests,
  public.membership_history TO authenticated;
GRANT UPDATE (name, logo_url, address) ON public.organizations TO authenticated;

DROP POLICY IF EXISTS "org_update" ON public.organizations;
CREATE POLICY "org_update" ON public.organizations
  FOR UPDATE TO authenticated
  USING (id = (SELECT public.my_org_id()) AND (SELECT public.is_crp()))
  WITH CHECK (id = (SELECT public.my_org_id()));

DROP POLICY IF EXISTS "join_codes_crp_read" ON public.join_codes;
CREATE POLICY "join_codes_crp_read" ON public.join_codes
  FOR SELECT TO authenticated
  USING (organization_id = (SELECT public.my_org_id()) AND (SELECT public.is_crp()));

DROP POLICY IF EXISTS "join_requests_read" ON public.join_requests;
CREATE POLICY "join_requests_read" ON public.join_requests
  FOR SELECT TO authenticated
  USING (user_id = (SELECT auth.uid())
    OR (organization_id = (SELECT public.my_org_id()) AND (SELECT public.is_crp())));

DROP POLICY IF EXISTS "membership_history_crp_read" ON public.membership_history;
CREATE POLICY "membership_history_crp_read" ON public.membership_history
  FOR SELECT TO authenticated
  USING (organization_id = (SELECT public.my_org_id()) AND (SELECT public.is_crp()));

-- ── Profiles ─────────────────────────────────────────────────────────────────
-- A profile is made together with its account, never by the app.
DROP POLICY IF EXISTS "profiles_insert_own" ON public.profiles;
REVOKE INSERT, DELETE, TRUNCATE ON public.profiles FROM anon, authenticated;

-- Applies to requests from the app only. The functions below do their own checks.
CREATE OR REPLACE FUNCTION public.guard_profile_access()
RETURNS TRIGGER LANGUAGE plpgsql SET search_path = public AS $$
BEGIN
  IF current_user NOT IN ('authenticated', 'anon') THEN
    RETURN NEW;
  END IF;
  IF NEW.role IS DISTINCT FROM OLD.role THEN
    RAISE EXCEPTION 'Roles are assigned by a CRP' USING ERRCODE = '42501';
  END IF;
  IF NEW.organization_id IS DISTINCT FROM OLD.organization_id THEN
    RAISE EXCEPTION 'Joining an organization needs the approval of a CRP' USING ERRCODE = '42501';
  END IF;
  IF NEW.email IS DISTINCT FROM OLD.email THEN
    RAISE EXCEPTION 'The email is changed with the account' USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS trg_profiles_guard_access ON public.profiles;
CREATE TRIGGER trg_profiles_guard_access
  BEFORE UPDATE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.guard_profile_access();

-- The account's email only changes after the new one is confirmed.
CREATE OR REPLACE FUNCTION public.handle_user_email()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  UPDATE public.profiles SET email = COALESCE(NEW.email, '') WHERE id = NEW.id;
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS on_auth_user_email_changed ON auth.users;
CREATE TRIGGER on_auth_user_email_changed
  AFTER UPDATE OF email ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_user_email();

-- ── Helpers, not open to the app ─────────────────────────────────────────────
DROP FUNCTION IF EXISTS public.create_organization(TEXT, TEXT);
DROP FUNCTION IF EXISTS public.require_crp_of(UUID);

-- Returns the caller's organization, or fails unless they are at least the given
-- 'member', 'crp' or 'owner'. Changes to one organization wait for each other.
CREATE OR REPLACE FUNCTION public.require_membership(needed TEXT)
RETURNS UUID LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  org UUID := public.my_org_id();
BEGIN
  PERFORM 1 FROM organizations WHERE id = org FOR UPDATE;
  IF NOT EXISTS (
    SELECT 1 FROM profiles p JOIN organizations o ON o.id = p.organization_id
    WHERE p.id = auth.uid() AND o.id = org
      AND CASE needed
            WHEN 'member' THEN TRUE
            WHEN 'crp' THEN p.role = 'crp'
            WHEN 'owner' THEN o.owner_id = p.id
            ELSE FALSE
          END
  ) THEN
    RAISE EXCEPTION '%', CASE needed
      WHEN 'owner' THEN 'Only the owner can do this'
      WHEN 'crp' THEN 'Only a CRP can do this'
      ELSE 'Only a member of an organization can do this' END
      USING ERRCODE = '42501';
  END IF;
  RETURN org;
END;
$$;

-- Returns the role of someone else in the organization, or fails. A CRP, the
-- owner included, can only be changed by the owner.
CREATE OR REPLACE FUNCTION public.require_manageable(org UUID, member_id UUID)
RETURNS TEXT LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  member_role TEXT;
BEGIN
  SELECT role INTO member_role FROM profiles
    WHERE id = member_id AND organization_id = org AND id <> auth.uid()
    FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'This is not another member of your organization' USING ERRCODE = '42501';
  END IF;
  IF member_role = 'crp' THEN
    PERFORM require_membership('owner');
  END IF;
  RETURN member_role;
END;
$$;

CREATE OR REPLACE FUNCTION public.log_membership(
  org UUID, what TEXT, member_id UUID, role_before TEXT DEFAULT NULL, role_after TEXT DEFAULT NULL)
RETURNS VOID LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  INSERT INTO membership_history
    (organization_id, event, user_id, person_name, actor_id, actor_name, old_role, new_role)
  VALUES (org, what,
    member_id, COALESCE((SELECT name FROM profiles WHERE id = member_id), ''),
    auth.uid(), COALESCE((SELECT name FROM profiles WHERE id = auth.uid()), ''),
    role_before, role_after)
$$;

-- Four letters and four digits, without the ones that are easy to mix up.
CREATE OR REPLACE FUNCTION public.set_join_code(org UUID)
RETURNS TEXT LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  letters CONSTANT TEXT := 'ABCDEFGHJKMNPQRSTUVWXYZ';
  digits  CONSTANT TEXT := '23456789';
  random  BYTEA;
  fresh   TEXT;
BEGIN
  LOOP
    -- Bytes 6 and 8 of a random id are partly fixed, so they are not used.
    random := uuid_send(gen_random_uuid());
    SELECT string_agg(substr(letters, get_byte(random, i) % length(letters) + 1, 1), '')
      INTO fresh FROM generate_series(0, 3) i;
    SELECT fresh || '-' || string_agg(substr(digits, get_byte(random, i) % length(digits) + 1, 1), '')
      INTO fresh FROM generate_series(10, 13) i;
    EXIT WHEN NOT EXISTS (SELECT 1 FROM join_codes WHERE code = fresh);
  END LOOP;
  INSERT INTO join_codes (organization_id, code) VALUES (org, fresh)
    ON CONFLICT (organization_id) DO UPDATE SET code = EXCLUDED.code, created_at = NOW();
  RETURN fresh;
END;
$$;

-- Looks a code up for the caller. A wrong one is counted, so this reports back
-- instead of failing, which would undo the count.
CREATE OR REPLACE FUNCTION public.check_join_code(join_code TEXT, OUT status TEXT, OUT org UUID)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  plain TEXT := upper(regexp_replace(COALESCE(join_code, ''), '[^A-Za-z0-9]', '', 'g'));
BEGIN
  -- One try at a time for each person.
  PERFORM 1 FROM profiles WHERE id = auth.uid() AND organization_id IS NULL FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Only someone without an organization can join one' USING ERRCODE = '42501';
  END IF;

  DELETE FROM join_guesses WHERE user_id = auth.uid() AND guessed_at < NOW() - INTERVAL '15 minutes';
  IF (SELECT count(*) FROM join_guesses WHERE user_id = auth.uid()) >= 5 THEN
    status := 'blocked';
    RETURN;
  END IF;

  SELECT organization_id INTO org FROM join_codes
    WHERE code = left(plain, 4) || '-' || substr(plain, 5);
  IF org IS NULL THEN
    INSERT INTO join_guesses (user_id) VALUES (auth.uid());
    status := 'not_found';
  ELSE
    status := 'found';
  END IF;
END;
$$;

-- ── What the apps call ───────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.withdraw_join_request()
RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  org UUID;
BEGIN
  PERFORM 1 FROM profiles WHERE id = auth.uid() FOR UPDATE;
  UPDATE join_requests SET status = 'withdrawn', decided_at = NOW()
    WHERE user_id = auth.uid() AND status = 'pending'
    RETURNING organization_id INTO org;
  IF org IS NOT NULL THEN
    PERFORM log_membership(org, 'withdrawn', auth.uid());
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.create_organization(org_name TEXT)
RETURNS UUID LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  org UUID;
BEGIN
  IF btrim(COALESCE(org_name, '')) = '' THEN
    RAISE EXCEPTION 'An organization needs a name' USING ERRCODE = '23514';
  END IF;
  PERFORM 1 FROM profiles WHERE id = auth.uid() AND organization_id IS NULL FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Only someone without an organization can create one' USING ERRCODE = '42501';
  END IF;

  PERFORM withdraw_join_request();
  INSERT INTO organizations (name, owner_id) VALUES (btrim(org_name), auth.uid())
    RETURNING id INTO org;
  UPDATE profiles SET organization_id = org, role = 'crp' WHERE id = auth.uid();
  PERFORM set_join_code(org);
  PERFORM log_membership(org, 'founded', auth.uid(), NULL, 'crp');
  RETURN org;
END;
$$;

CREATE OR REPLACE FUNCTION public.new_join_code()
RETURNS TEXT LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  org UUID := require_membership('crp');
BEGIN
  PERFORM log_membership(org, 'code_changed', NULL);
  RETURN set_join_code(org);
END;
$$;

-- Answers {status: found, name, logo_url}, {status: not_found} or {status: blocked}.
CREATE OR REPLACE FUNCTION public.find_organization(join_code TEXT)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  answer RECORD;
BEGIN
  SELECT * INTO answer FROM check_join_code(join_code);
  IF answer.status <> 'found' THEN
    RETURN jsonb_build_object('status', answer.status);
  END IF;
  RETURN (SELECT jsonb_build_object('status', 'found', 'name', name, 'logo_url', logo_url)
          FROM organizations WHERE id = answer.org);
END;
$$;

-- Answers {status: requested}, {status: not_found} or {status: blocked}.
CREATE OR REPLACE FUNCTION public.request_to_join(join_code TEXT)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  answer RECORD;
BEGIN
  SELECT * INTO answer FROM check_join_code(join_code);
  IF answer.status <> 'found' THEN
    RETURN jsonb_build_object('status', answer.status);
  END IF;
  IF EXISTS (SELECT 1 FROM join_requests WHERE user_id = auth.uid() AND status = 'pending') THEN
    RAISE EXCEPTION 'Withdraw your other request first' USING ERRCODE = '23505';
  END IF;

  INSERT INTO join_requests (organization_id, user_id, organization_name, person_name, person_email)
    SELECT o.id, p.id, o.name, p.name, p.email
    FROM organizations o, profiles p WHERE o.id = answer.org AND p.id = auth.uid();
  PERFORM log_membership(answer.org, 'requested', auth.uid());
  RETURN jsonb_build_object('status', 'requested');
END;
$$;

CREATE OR REPLACE FUNCTION public.decide_join_request(
  request_id UUID, approve BOOLEAN, new_role TEXT DEFAULT 'vo')
RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  org    UUID := require_membership('crp');
  person UUID;
BEGIN
  IF approve AND new_role = 'crp' THEN
    PERFORM require_membership('owner');
  END IF;

  -- The person first, then the request, in the same order as everywhere else.
  SELECT user_id INTO person FROM join_requests WHERE id = request_id AND organization_id = org;
  PERFORM 1 FROM profiles WHERE id = person FOR UPDATE;
  UPDATE join_requests
    SET status = CASE WHEN approve THEN 'approved' ELSE 'rejected' END, decided_at = NOW()
    WHERE id = request_id AND organization_id = org AND status = 'pending';
  IF NOT FOUND THEN
    RAISE EXCEPTION 'This request is no longer waiting' USING ERRCODE = '42501';
  END IF;

  IF approve THEN
    UPDATE profiles SET organization_id = org, role = new_role
      WHERE id = person AND organization_id IS NULL;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'This person is already in an organization' USING ERRCODE = '42501';
    END IF;
    PERFORM log_membership(org, 'approved', person, NULL, new_role);
  ELSE
    PERFORM log_membership(org, 'rejected', person);
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.set_member_role(member_id UUID, new_role TEXT)
RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  org         UUID := require_membership('crp');
  role_before TEXT := require_manageable(org, member_id);
BEGIN
  IF new_role = 'crp' THEN
    PERFORM require_membership('owner');
  END IF;
  IF new_role = role_before THEN
    RETURN;
  END IF;
  UPDATE profiles SET role = new_role WHERE id = member_id;
  PERFORM log_membership(org, 'role_changed', member_id, role_before, new_role);
END;
$$;

CREATE OR REPLACE FUNCTION public.transfer_ownership(member_id UUID)
RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  org         UUID := require_membership('owner');
  role_before TEXT := require_manageable(org, member_id);
BEGIN
  UPDATE profiles SET role = 'crp' WHERE id = member_id;
  UPDATE organizations SET owner_id = member_id WHERE id = org;
  PERFORM log_membership(org, 'ownership_transferred', member_id, role_before, 'crp');
END;
$$;

CREATE OR REPLACE FUNCTION public.remove_member(member_id UUID)
RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  org         UUID := require_membership('crp');
  role_before TEXT := require_manageable(org, member_id);
BEGIN
  UPDATE profiles SET organization_id = NULL, role = 'vo' WHERE id = member_id;
  PERFORM log_membership(org, 'removed', member_id, role_before);
END;
$$;

CREATE OR REPLACE FUNCTION public.leave_organization()
RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  org         UUID := require_membership('member');
  role_before TEXT;
BEGIN
  IF EXISTS (SELECT 1 FROM organizations WHERE id = org AND owner_id = auth.uid()) THEN
    RAISE EXCEPTION 'Transfer ownership before leaving' USING ERRCODE = '42501';
  END IF;
  SELECT role INTO role_before FROM profiles WHERE id = auth.uid();
  UPDATE profiles SET organization_id = NULL, role = 'vo' WHERE id = auth.uid();
  PERFORM log_membership(org, 'left', auth.uid(), role_before);
END;
$$;

-- Organizations from before the codes get one.
DO $$ BEGIN
  PERFORM public.set_join_code(id) FROM public.organizations o
    WHERE NOT EXISTS (SELECT 1 FROM public.join_codes WHERE organization_id = o.id);
END $$;

-- ── Records ──────────────────────────────────────────────────────────────────
-- A record belongs to an organization or to a person, for good. What it refers
-- to has to be in the same space.
CREATE OR REPLACE FUNCTION public.guard_space()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  rec    JSONB := to_jsonb(NEW);
  org    UUID := rec->>'organization_id';
  person UUID := rec->>'person_id';
  source TEXT;
  link   UUID;
  same   BOOLEAN;
BEGIN
  IF TG_OP = 'UPDATE' AND (org IS DISTINCT FROM (to_jsonb(OLD)->>'organization_id')::UUID
      OR person IS DISTINCT FROM (to_jsonb(OLD)->>'person_id')::UUID) THEN
    RAISE EXCEPTION 'A record cannot move to another space' USING ERRCODE = '42501';
  END IF;

  FOREACH source IN ARRAY ARRAY['missions', 'aircraft', 'equipment'] LOOP
    link := rec->>(CASE source WHEN 'missions' THEN 'mission_id' ELSE source || '_id' END);
    CONTINUE WHEN link IS NULL;
    EXECUTE format('SELECT EXISTS (SELECT 1 FROM public.%I WHERE id = $1
        AND organization_id IS NOT DISTINCT FROM $2 AND person_id IS NOT DISTINCT FROM $3)', source)
      INTO same USING link, org, person;
    IF NOT same THEN
      RAISE EXCEPTION 'This refers to something outside its own space' USING ERRCODE = '42501';
    END IF;
  END LOOP;
  RETURN NEW;
END;
$$;

DO $$
DECLARE
  t TEXT;
BEGIN
  FOREACH t IN ARRAY ARRAY[
    'aircraft', 'equipment', 'missions', 'mission_crew', 'flight_plans', 'hira_rows',
    'checklist_items', 'fit_to_fly_records', 'fit_to_fly_batteries', 'flight_logs',
    'mission_flights', 'mission_equipment', 'maintenance_logs', 'battery_logs',
    'incident_reports'
  ] LOOP
    EXECUTE format('ALTER TABLE public.%I
      ADD COLUMN IF NOT EXISTS person_id UUID REFERENCES public.profiles(id) ON DELETE CASCADE', t);
    EXECUTE format('ALTER TABLE public.%I
      DROP CONSTRAINT IF EXISTS %I,
      ADD CONSTRAINT %I CHECK (num_nonnulls(organization_id, person_id) = 1)',
      t, t || '_one_space', t || '_one_space');
    EXECUTE format('CREATE INDEX IF NOT EXISTS %I ON public.%I(person_id)', 'idx_' || t || '_person', t);

    EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', t || '_org_isolation', t);
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', t || '_own_spaces', t);
    EXECUTE format('CREATE POLICY %I ON public.%I FOR ALL TO authenticated
      USING (organization_id = (SELECT public.my_org_id()) OR person_id = (SELECT auth.uid()))
      WITH CHECK (organization_id = (SELECT public.my_org_id()) OR person_id = (SELECT auth.uid()))',
      t || '_own_spaces', t);
  END LOOP;

  -- Approvals only exist in organizations, but have to match their mission too.
  FOREACH t IN ARRAY ARRAY[
    'aircraft', 'equipment', 'missions', 'mission_crew', 'flight_plans', 'hira_rows',
    'checklist_items', 'fit_to_fly_records', 'fit_to_fly_batteries', 'flight_logs',
    'mission_flights', 'mission_equipment', 'maintenance_logs', 'battery_logs',
    'incident_reports', 'concurrences'
  ] LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS %I ON public.%I', 'trg_' || t || '_guard_space', t);
    EXECUTE format('CREATE TRIGGER %I BEFORE INSERT OR UPDATE ON public.%I
      FOR EACH ROW EXECUTE FUNCTION public.guard_space()', 'trg_' || t || '_guard_space', t);
  END LOOP;
END $$;

CREATE UNIQUE INDEX IF NOT EXISTS missions_ref_person_unique
  ON public.missions(mission_ref, person_id) WHERE person_id IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS aircraft_serial_person_unique
  ON public.aircraft(serial_number, person_id) WHERE person_id IS NOT NULL AND serial_number <> '';
CREATE UNIQUE INDEX IF NOT EXISTS equipment_code_person_unique
  ON public.equipment(equipment_code, person_id) WHERE person_id IS NOT NULL AND equipment_code <> '';

-- ── Files ────────────────────────────────────────────────────────────────────
-- Stored under the id of the organization or person they belong to.
INSERT INTO storage.buckets (id, name, public)
  VALUES ('uas-photos', 'uas-photos', false), ('mission-documents', 'mission-documents', false)
  ON CONFLICT (id) DO NOTHING;

CREATE OR REPLACE FUNCTION public.is_my_folder(file_name TEXT)
RETURNS BOOLEAN LANGUAGE sql STABLE SET search_path = public AS $$
  SELECT COALESCE((storage.foldername(file_name))[1]
    IN (public.my_org_id()::TEXT, auth.uid()::TEXT), FALSE)
$$;

DROP POLICY IF EXISTS "uas_photos_org_read" ON storage.objects;
DROP POLICY IF EXISTS "uas_photos_org_upload" ON storage.objects;
DROP POLICY IF EXISTS "mission_documents_org_auth 1ymhm0n_0" ON storage.objects;
DROP POLICY IF EXISTS "mission_documents_org_auth 1ymhm0n_1" ON storage.objects;
DROP POLICY IF EXISTS "mission_documents_org_auth 1ymhm0n_2" ON storage.objects;
DROP POLICY IF EXISTS "mission_documents_org_auth 1ymhm0n_3" ON storage.objects;

DROP POLICY IF EXISTS "fms_files_read" ON storage.objects;
CREATE POLICY "fms_files_read" ON storage.objects FOR SELECT TO authenticated
  USING (bucket_id IN ('uas-photos', 'mission-documents') AND public.is_my_folder(name));
DROP POLICY IF EXISTS "fms_files_add" ON storage.objects;
CREATE POLICY "fms_files_add" ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (bucket_id IN ('uas-photos', 'mission-documents') AND public.is_my_folder(name));
DROP POLICY IF EXISTS "fms_documents_replace" ON storage.objects;
CREATE POLICY "fms_documents_replace" ON storage.objects FOR UPDATE TO authenticated
  USING (bucket_id = 'mission-documents' AND public.is_my_folder(name))
  WITH CHECK (bucket_id = 'mission-documents' AND public.is_my_folder(name));
DROP POLICY IF EXISTS "fms_documents_delete" ON storage.objects;
CREATE POLICY "fms_documents_delete" ON storage.objects FOR DELETE TO authenticated
  USING (bucket_id = 'mission-documents' AND public.is_my_folder(name));

-- ── Which functions the apps may call ────────────────────────────────────────
REVOKE EXECUTE ON FUNCTION
  public.require_membership(TEXT),
  public.require_manageable(UUID, UUID),
  public.log_membership(UUID, TEXT, UUID, TEXT, TEXT),
  public.set_join_code(UUID),
  public.check_join_code(TEXT),
  public.guard_space(),
  public.handle_user_email(),
  public.is_my_folder(TEXT),
  public.create_organization(TEXT),
  public.new_join_code(),
  public.find_organization(TEXT),
  public.request_to_join(TEXT),
  public.withdraw_join_request(),
  public.decide_join_request(UUID, BOOLEAN, TEXT),
  public.set_member_role(UUID, TEXT),
  public.transfer_ownership(UUID),
  public.remove_member(UUID),
  public.leave_organization()
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION
  public.is_my_folder(TEXT),
  public.create_organization(TEXT),
  public.new_join_code(),
  public.find_organization(TEXT),
  public.request_to_join(TEXT),
  public.withdraw_join_request(),
  public.decide_join_request(UUID, BOOLEAN, TEXT),
  public.set_member_role(UUID, TEXT),
  public.transfer_ownership(UUID),
  public.remove_member(UUID),
  public.leave_organization()
  TO authenticated;
