-- ════════════════════════════════════════════════════════════════════════════
-- DUAS FMS — Initial Seed
-- Run ONCE in the Supabase SQL Editor after schema.sql
-- Creates: 1 organization + 1 CRP admin account
-- ════════════════════════════════════════════════════════════════════════════
--
-- Set v_email and v_password below before running, and do not commit them.
-- ════════════════════════════════════════════════════════════════════════════

DO $$
DECLARE
  v_org_id   UUID;
  v_user_id  UUID := gen_random_uuid();
  v_email    TEXT := '';  -- the admin's email address
  v_password TEXT := '';  -- at least 12 characters
BEGIN
  IF v_email = '' OR length(v_password) < 12 THEN
    RAISE EXCEPTION 'Set v_email and a v_password of at least 12 characters first';
  END IF;

  -- ── 1. Organization ─────────────────────────────────────────────────────
  INSERT INTO public.organizations (name, code, address)
  VALUES ('Davao UAS', 'DUAS', 'Davao City, Philippines')
  RETURNING id INTO v_org_id;

  RAISE NOTICE 'Created organization: DUAS (id: %)', v_org_id;

  -- ── 2. Supabase Auth user ────────────────────────────────────────────────
  -- Direct insert into auth.users (requires admin/SQL Editor access)
  INSERT INTO auth.users (
    instance_id,
    id,
    aud,
    role,
    email,
    encrypted_password,
    email_confirmed_at,
    last_sign_in_at,
    raw_app_meta_data,
    raw_user_meta_data,
    is_super_admin,
    created_at,
    updated_at,
    confirmation_token,
    email_change,
    email_change_token_new,
    recovery_token
  ) VALUES (
    '00000000-0000-0000-0000-000000000000',  -- instance_id
    v_user_id,
    'authenticated',
    'authenticated',
    v_email,
    crypt(v_password, gen_salt('bf')),
    NOW(),           -- email pre-confirmed
    NOW(),
    '{"provider":"email","providers":["email"]}',
    '{}',
    FALSE,
    NOW(),
    NOW(),
    '', '', '', ''
  );

  -- Auth identity record (required for Supabase sign-in to work)
  INSERT INTO auth.identities (
    id,
    user_id,
    identity_data,
    provider,
    provider_id,
    last_sign_in_at,
    created_at,
    updated_at
  ) VALUES (
    gen_random_uuid(),
    v_user_id,
    jsonb_build_object('sub', v_user_id::text, 'email', v_email),
    'email',
    v_user_id::text,   -- provider_id for email = user id
    NOW(),
    NOW(),
    NOW()
  );

  RAISE NOTICE 'Created auth user: % (id: %)', v_email, v_user_id;

  -- ── 3. Profile (trigger auto-creates a bare row; we update it) ───────────
  -- Wait a moment for the trigger, then update with full data
  UPDATE public.profiles
  SET
    name              = 'DUAS Administrator',
    role              = 'crp',
    unit              = 'UAS Operations Command',
    organization_id   = v_org_id
  WHERE id = v_user_id;

  -- If trigger hasn't fired yet, insert directly
  IF NOT FOUND THEN
    INSERT INTO public.profiles (id, name, email, role, unit, organization_id)
    VALUES (v_user_id, 'DUAS Administrator', v_email, 'crp',
            'UAS Operations Command', v_org_id);
  END IF;

  RAISE NOTICE 'Seed complete.  org_id=%, admin_id=%', v_org_id, v_user_id;

END $$;
