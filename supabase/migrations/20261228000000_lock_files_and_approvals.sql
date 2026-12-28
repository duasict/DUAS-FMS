-- Files in the cloud belong to one organization, and only a CRP decides on a
-- mission. From here on:
--   * photos are stored under <organization id>/..., and only members of that
--     organization can add or read them
--   * the app can no longer add files to any other bucket, except mission
--     documents, which have their own rules
--   * a decision on a mission is only recorded when a CRP of the same
--     organization makes it
-- Safe to run more than once.

-- ── Photos ───────────────────────────────────────────────────────────────────
-- These two were made in the dashboard. The upload rule covered every bucket.
DROP POLICY IF EXISTS "Authenticated users can read 13q25d3_0" ON storage.objects;
DROP POLICY IF EXISTS "Authenticated users can upload 13q25d3_0" ON storage.objects;

DROP POLICY IF EXISTS "uas_photos_org_read" ON storage.objects;
CREATE POLICY "uas_photos_org_read" ON storage.objects
  FOR SELECT TO authenticated
  USING (bucket_id = 'uas-photos'
    AND (storage.foldername(name))[1] = public.my_org_id()::TEXT);

DROP POLICY IF EXISTS "uas_photos_org_upload" ON storage.objects;
CREATE POLICY "uas_photos_org_upload" ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (bucket_id = 'uas-photos'
    AND (storage.foldername(name))[1] = public.my_org_id()::TEXT);

-- ── Decisions on missions ────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.is_crp()
RETURNS BOOLEAN LANGUAGE SQL STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'crp'
  )
$$;
REVOKE EXECUTE ON FUNCTION public.is_crp() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_crp() TO authenticated;

-- Applies to requests from the app only. A phone sends its whole mission, with
-- any decision it holds, so the decision is left out and the rest is saved.
CREATE OR REPLACE FUNCTION public.guard_mission_decision()
RETURNS TRIGGER LANGUAGE plpgsql SET search_path = public AS $$
BEGIN
  IF current_user NOT IN ('authenticated', 'anon') THEN
    RETURN NEW;
  END IF;
  IF current_user = 'authenticated' AND public.is_crp() THEN
    RETURN NEW;
  END IF;

  IF TG_OP = 'INSERT' THEN
    NEW.crp_concurrence_status := '';
  ELSE
    NEW.crp_concurrence_status := OLD.crp_concurrence_status;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_missions_guard_decision ON public.missions;
CREATE TRIGGER trg_missions_guard_decision
  BEFORE INSERT OR UPDATE ON public.missions
  FOR EACH ROW EXECUTE FUNCTION public.guard_mission_decision();

DROP POLICY IF EXISTS "concurrences_org_isolation" ON public.concurrences;
DROP POLICY IF EXISTS "concurrences_org_read" ON public.concurrences;
CREATE POLICY "concurrences_org_read" ON public.concurrences
  FOR SELECT USING (organization_id = public.my_org_id());
DROP POLICY IF EXISTS "concurrences_crp_write" ON public.concurrences;
CREATE POLICY "concurrences_crp_write" ON public.concurrences
  FOR ALL TO authenticated
  USING (organization_id = public.my_org_id() AND public.is_crp())
  WITH CHECK (organization_id = public.my_org_id() AND public.is_crp());
