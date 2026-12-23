-- Users could change their own role and organization, because the update policy
-- on profiles covers the whole row. From here on:
--   * a user may join an organization once, with its code, and only as a
--     regular member
--   * roles are changed, and members removed, by a CRP of the same organization
--   * founding an organization makes its founder CRP in one step
-- Safe to run more than once.

-- Applies to requests from the app only. The functions below, and the SQL
-- Editor, run as the database owner and do their own checks.
CREATE OR REPLACE FUNCTION public.guard_profile_access()
RETURNS TRIGGER LANGUAGE plpgsql SET search_path = public AS $$
BEGIN
  IF current_user NOT IN ('authenticated', 'anon') THEN
    RETURN NEW;
  END IF;

  IF TG_OP = 'INSERT' THEN
    IF NEW.role <> 'vo' THEN
      RAISE EXCEPTION 'Roles are assigned by a CRP' USING ERRCODE = '42501';
    END IF;
    RETURN NEW;
  END IF;

  IF NEW.role IS DISTINCT FROM OLD.role THEN
    RAISE EXCEPTION 'Roles are assigned by a CRP' USING ERRCODE = '42501';
  END IF;

  IF NEW.organization_id IS DISTINCT FROM OLD.organization_id THEN
    IF OLD.organization_id IS NOT NULL THEN
      RAISE EXCEPTION 'Only a CRP can move a member out of an organization'
        USING ERRCODE = '42501';
    END IF;
    -- A role held elsewhere does not carry over to the new organization.
    NEW.role := 'vo';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_profiles_guard_access ON public.profiles;
CREATE TRIGGER trg_profiles_guard_access
  BEFORE INSERT OR UPDATE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.guard_profile_access();

DROP POLICY IF EXISTS "profiles_update_own" ON public.profiles;
CREATE POLICY "profiles_update_own" ON public.profiles
  FOR UPDATE USING (id = auth.uid()) WITH CHECK (id = auth.uid());

-- Organizations are created through create_organization() only.
DROP POLICY IF EXISTS "org_insert" ON public.organizations;

CREATE OR REPLACE FUNCTION public.create_organization(org_name TEXT, org_code TEXT)
RETURNS UUID LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  new_org_id UUID;
BEGIN
  PERFORM 1 FROM public.profiles
    WHERE id = auth.uid() AND organization_id IS NULL
    FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Only a user without an organization can create one'
      USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.organizations (name, code)
    VALUES (org_name, org_code)
    RETURNING id INTO new_org_id;
  UPDATE public.profiles
    SET organization_id = new_org_id, role = 'crp',
        account_type = 'organizational'
    WHERE id = auth.uid();
  RETURN new_org_id;
END;
$$;

-- Fails unless the caller is a CRP and the member is someone else in the same
-- organization.
CREATE OR REPLACE FUNCTION public.require_crp_of(member_id UUID)
RETURNS VOID LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM public.profiles caller
    JOIN public.profiles member
      ON member.organization_id = caller.organization_id
    WHERE caller.id = auth.uid()
      AND caller.role = 'crp'
      AND member.id = member_id
      AND member.id <> caller.id
  ) THEN
    RAISE EXCEPTION 'Only a CRP can manage members of their organization'
      USING ERRCODE = '42501';
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.set_member_role(member_id UUID, new_role TEXT)
RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  PERFORM public.require_crp_of(member_id);
  UPDATE public.profiles SET role = new_role WHERE id = member_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.remove_member(member_id UUID)
RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  PERFORM public.require_crp_of(member_id);
  UPDATE public.profiles
    SET organization_id = NULL, role = 'vo'
    WHERE id = member_id;
END;
$$;

REVOKE EXECUTE ON FUNCTION
  public.create_organization(TEXT, TEXT),
  public.require_crp_of(UUID),
  public.set_member_role(UUID, TEXT),
  public.remove_member(UUID)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION
  public.create_organization(TEXT, TEXT),
  public.set_member_role(UUID, TEXT),
  public.remove_member(UUID)
  TO authenticated;
