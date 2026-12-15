-- ============================================================================
-- Single-device login + admin user-management helpers
-- Run once in the Supabase SQL editor (safe to re-run).
--
-- Rule: a student account is bound to ONE phone. The first phone that logs in
-- with a password claims the account. Any other phone is refused at login and
-- signed out at startup/resume. Only an admin can release the binding
-- ("Reset device") so the student can move to a new phone. Admins are exempt.
-- ============================================================================

-- 1. Binding table -----------------------------------------------------------
-- Kept OUT of `profiles` on purpose: students can update their own profile
-- row, so a device column there could be cleared by the student themselves.
-- This table has RLS on and NO policies, so only the SECURITY DEFINER
-- functions below can read or write it.
CREATE TABLE IF NOT EXISTS public.user_devices (
  user_id      uuid PRIMARY KEY REFERENCES public.profiles(id) ON DELETE CASCADE,
  device_id    text        NOT NULL,
  device_name  text,
  platform     text,
  bound_at     timestamptz NOT NULL DEFAULT now(),
  last_seen_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.user_devices ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.user_devices FROM anon, authenticated;

-- How many times an account was refused on another phone (a sharing signal
-- shown to the admin).
ALTER TABLE public.user_devices
  ADD COLUMN IF NOT EXISTS blocked_attempts integer NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS last_blocked_at timestamptz,
  ADD COLUMN IF NOT EXISTS last_blocked_device text;

-- 2. claim_device: called right after a PASSWORD login ----------------------
-- Binds the account to this phone if it is free; otherwise refuses.
CREATE OR REPLACE FUNCTION public.claim_device(
  p_device_id text,
  p_device_name text DEFAULT NULL,
  p_platform text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_row public.user_devices%ROWTYPE;
BEGIN
  IF v_user_id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'code', 'unauthenticated');
  END IF;

  IF public.is_admin() THEN
    RETURN jsonb_build_object('ok', true, 'code', 'admin');
  END IF;

  IF p_device_id IS NULL OR btrim(p_device_id) = '' THEN
    RETURN jsonb_build_object('ok', false, 'code', 'invalid_device');
  END IF;

  SELECT * INTO v_row FROM public.user_devices
  WHERE user_id = v_user_id
  FOR UPDATE;

  IF NOT FOUND THEN
    INSERT INTO public.user_devices (user_id, device_id, device_name, platform)
    VALUES (v_user_id, p_device_id, p_device_name, p_platform);
    RETURN jsonb_build_object('ok', true, 'code', 'bound');
  END IF;

  IF v_row.device_id = p_device_id THEN
    UPDATE public.user_devices
    SET last_seen_at = now(),
        device_name = COALESCE(p_device_name, device_name),
        platform = COALESCE(p_platform, platform)
    WHERE user_id = v_user_id;
    RETURN jsonb_build_object('ok', true, 'code', 'same_device');
  END IF;

  UPDATE public.user_devices
  SET blocked_attempts = blocked_attempts + 1,
      last_blocked_at = now(),
      last_blocked_device = p_device_name
  WHERE user_id = v_user_id;

  RETURN jsonb_build_object(
    'ok', false,
    'code', 'device_mismatch',
    'device_name', v_row.device_name,
    'bound_at', v_row.bound_at
  );
END;
$function$;

-- 3. verify_device: called on app start / resume ----------------------------
-- NEVER binds. An unbound account must log in with a password again, so a
-- phone that kept an old session cannot grab the account after an admin
-- reset.
CREATE OR REPLACE FUNCTION public.verify_device(p_device_id text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_row public.user_devices%ROWTYPE;
BEGIN
  IF v_user_id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'code', 'unauthenticated');
  END IF;

  IF public.is_admin() THEN
    RETURN jsonb_build_object('ok', true, 'code', 'admin');
  END IF;

  SELECT * INTO v_row FROM public.user_devices WHERE user_id = v_user_id;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'code', 'not_bound');
  END IF;

  IF v_row.device_id <> p_device_id THEN
    RETURN jsonb_build_object(
      'ok', false,
      'code', 'device_mismatch',
      'device_name', v_row.device_name
    );
  END IF;

  UPDATE public.user_devices SET last_seen_at = now() WHERE user_id = v_user_id;
  RETURN jsonb_build_object('ok', true, 'code', 'same_device');
END;
$function$;

-- 4. Admin: list every binding (merged into the user list in the app) ------
CREATE OR REPLACE FUNCTION public.admin_get_user_devices()
RETURNS TABLE (
  user_id uuid,
  device_name text,
  platform text,
  bound_at timestamptz,
  last_seen_at timestamptz,
  blocked_attempts integer,
  last_blocked_at timestamptz,
  last_blocked_device text
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
BEGIN
  PERFORM public.assert_is_admin();
  RETURN QUERY
  SELECT d.user_id, d.device_name, d.platform, d.bound_at, d.last_seen_at,
         d.blocked_attempts, d.last_blocked_at, d.last_blocked_device
  FROM public.user_devices d;
END;
$function$;

-- 5. Admin: release the binding so the student can log in on a new phone ----
CREATE OR REPLACE FUNCTION public.admin_reset_user_device(p_user_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
BEGIN
  PERFORM public.assert_is_admin();
  DELETE FROM public.user_devices WHERE user_id = p_user_id;
  RETURN FOUND;
END;
$function$;

-- 6. Admin: set an exact access end date (fix mistakes, shorten, custom date)
-- p_until NULL = lifetime access.
CREATE OR REPLACE FUNCTION public.admin_set_access_until(
  p_user_id uuid,
  p_until timestamptz
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
BEGIN
  PERFORM public.assert_is_admin();
  UPDATE public.profiles
  SET is_verified = TRUE,
      verified_until = p_until,
      updated_at = now()
  WHERE id = p_user_id;
END;
$function$;

-- 7. Grants ------------------------------------------------------------------
REVOKE ALL ON FUNCTION public.claim_device(text, text, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.verify_device(text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.admin_get_user_devices() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.admin_reset_user_device(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.admin_set_access_until(uuid, timestamptz) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.claim_device(text, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.verify_device(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_get_user_devices() TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_reset_user_device(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_set_access_until(uuid, timestamptz) TO authenticated;

-- Make PostgREST see the new functions immediately.
NOTIFY pgrst, 'reload schema';
