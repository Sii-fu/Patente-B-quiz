-- ============================================================================
-- Device lock: 6-hour window + 3 phone changes per 7 days
-- Run once in the Supabase SQL editor, AFTER 2026-12-15_single_device_login.sql
-- (safe to re-run). Do not re-run the 12-15 file afterwards: it would bring
-- back the old permanent lock.
--
-- Old rule: an account stayed on its first phone until an admin reset it.
-- New rule, when a student logs in on a different phone:
--   * linked phone used in the last 6 hours        -> refused (in_use)
--   * already 3 phone changes in the last 7 days   -> refused (switch_limit)
--   * otherwise                                    -> the new phone takes over
-- The old phone is signed out by verify_device (unchanged), which the app
-- calls on start, on resume and every 5 minutes while open. That same call
-- keeps last_seen_at fresh.
-- ============================================================================

-- 1. History of phone changes (same protection as user_devices: RLS on, no
--    policies, only the SECURITY DEFINER functions can touch it).
CREATE TABLE IF NOT EXISTS public.user_device_switches (
  id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id     uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  switched_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS user_device_switches_user_time_idx
  ON public.user_device_switches (user_id, switched_at);

ALTER TABLE public.user_device_switches ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.user_device_switches FROM anon, authenticated;

-- 2. claim_device: called right after a password login.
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
  c_idle_window   constant interval := interval '6 hours';
  c_switch_period constant interval := interval '7 days';
  c_max_switches  constant integer  := 3;
  v_user_id uuid := auth.uid();
  v_row public.user_devices%ROWTYPE;
  v_switches integer;
  v_reason text;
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

  -- First phone, or first login after an admin reset.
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

  -- A different phone.
  IF v_row.last_seen_at > now() - c_idle_window THEN
    v_reason := 'in_use';
  ELSE
    SELECT count(*) INTO v_switches
    FROM public.user_device_switches
    WHERE user_id = v_user_id
      AND switched_at > now() - c_switch_period;

    IF v_switches >= c_max_switches THEN
      v_reason := 'switch_limit';
    END IF;
  END IF;

  IF v_reason IS NOT NULL THEN
    UPDATE public.user_devices
    SET blocked_attempts = blocked_attempts + 1,
        last_blocked_at = now(),
        last_blocked_device = p_device_name
    WHERE user_id = v_user_id;

    -- `code` stays 'device_mismatch' for both cases: app versions already
    -- installed only lock on that code. Newer versions also read `reason`.
    RETURN jsonb_build_object(
      'ok', false,
      'code', 'device_mismatch',
      'reason', v_reason,
      'device_name', v_row.device_name,
      'bound_at', v_row.bound_at
    );
  END IF;

  UPDATE public.user_devices
  SET device_id = p_device_id,
      device_name = p_device_name,
      platform = p_platform,
      bound_at = now(),
      last_seen_at = now()
  WHERE user_id = v_user_id;

  INSERT INTO public.user_device_switches (user_id) VALUES (v_user_id);

  RETURN jsonb_build_object('ok', true, 'code', 'switched');
END;
$function$;

-- 3. Admin reset also gives the student a fresh set of phone changes.
CREATE OR REPLACE FUNCTION public.admin_reset_user_device(p_user_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
BEGIN
  PERFORM public.assert_is_admin();
  DELETE FROM public.user_device_switches WHERE user_id = p_user_id;
  DELETE FROM public.user_devices WHERE user_id = p_user_id;
  RETURN FOUND;
END;
$function$;

-- 4. Grants (same as before).
REVOKE ALL ON FUNCTION public.claim_device(text, text, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.admin_reset_user_device(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.claim_device(text, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_reset_user_device(uuid) TO authenticated;

NOTIFY pgrst, 'reload schema';
