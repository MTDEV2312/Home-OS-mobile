CREATE EXTENSION IF NOT EXISTS pg_net WITH SCHEMA extensions;

CREATE TABLE IF NOT EXISTS public.device_tokens (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  token text NOT NULL,
  platform text NOT NULL CHECK (platform IN ('android', 'ios', 'web')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT device_tokens_user_token_unique UNIQUE (user_id, token)
);

CREATE INDEX IF NOT EXISTS device_tokens_user_id_idx
  ON public.device_tokens (user_id);

ALTER TABLE public.device_tokens ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.device_tokens FROM anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.device_tokens TO authenticated;

CREATE POLICY device_tokens_select_own
  ON public.device_tokens
  FOR SELECT
  TO authenticated
  USING ((select auth.uid()) = user_id);

CREATE POLICY device_tokens_insert_own
  ON public.device_tokens
  FOR INSERT
  TO authenticated
  WITH CHECK ((select auth.uid()) = user_id);

CREATE POLICY device_tokens_update_own
  ON public.device_tokens
  FOR UPDATE
  TO authenticated
  USING ((select auth.uid()) = user_id)
  WITH CHECK ((select auth.uid()) = user_id);

CREATE POLICY device_tokens_delete_own
  ON public.device_tokens
  FOR DELETE
  TO authenticated
  USING ((select auth.uid()) = user_id);

CREATE SCHEMA IF NOT EXISTS private;
REVOKE ALL ON SCHEMA private FROM PUBLIC, anon, authenticated;

CREATE TABLE IF NOT EXISTS private.push_dispatch_config (
  key text PRIMARY KEY,
  value text NOT NULL
);

ALTER TABLE private.push_dispatch_config ENABLE ROW LEVEL SECURITY;

INSERT INTO private.push_dispatch_config (key, value)
VALUES
  (
    'webhook_url',
    'https://tceolhopduqpnnxfialy.supabase.co/functions/v1/household-push-dispatch'
  ),
  (
    'webhook_secret',
    encode(extensions.gen_random_bytes(32), 'hex')
  )
ON CONFLICT (key) DO NOTHING;

CREATE OR REPLACE FUNCTION public.verify_push_webhook_secret(candidate text)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  expected text;
BEGIN
  IF candidate IS NULL OR length(candidate) = 0 THEN
    RETURN false;
  END IF;

  SELECT c.value INTO expected
  FROM private.push_dispatch_config c
  WHERE c.key = 'webhook_secret';

  IF expected IS NULL OR length(expected) = 0 THEN
    RETURN false;
  END IF;

  RETURN extensions.digest(candidate, 'sha256') = extensions.digest(expected, 'sha256');
END;
$$;

REVOKE ALL ON FUNCTION public.verify_push_webhook_secret(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.verify_push_webhook_secret(text) TO service_role;

CREATE OR REPLACE FUNCTION private.notify_household_push()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  webhook_url text;
  webhook_secret text;
  actor uuid;
  payload jsonb;
BEGIN
  SELECT c.value INTO webhook_url
  FROM private.push_dispatch_config c
  WHERE c.key = 'webhook_url';

  SELECT c.value INTO webhook_secret
  FROM private.push_dispatch_config c
  WHERE c.key = 'webhook_secret';

  IF webhook_url IS NULL OR webhook_secret IS NULL THEN
    RETURN NEW;
  END IF;

  actor := COALESCE(
    (select auth.uid()),
    CASE WHEN TG_OP = 'INSERT' THEN NEW.creator_id ELSE NULL END
  );

  payload := jsonb_build_object(
    'table', TG_TABLE_NAME,
    'event', TG_OP,
    'household_id', NEW.household_id,
    'actor_id', actor,
    'record', to_jsonb(NEW),
    'old_record', CASE WHEN TG_OP = 'UPDATE' THEN to_jsonb(OLD) ELSE NULL END
  );

  PERFORM net.http_post(
    url := webhook_url,
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-webhook-secret', webhook_secret
    ),
    body := payload
  );

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.notify_household_push() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_tasks_household_push ON public.tasks;
DROP TRIGGER IF EXISTS trg_tasks_household_push_insert ON public.tasks;
DROP TRIGGER IF EXISTS trg_tasks_household_push_update ON public.tasks;

CREATE TRIGGER trg_tasks_household_push_insert
  AFTER INSERT ON public.tasks
  FOR EACH ROW
  EXECUTE FUNCTION private.notify_household_push();

CREATE TRIGGER trg_tasks_household_push_update
  AFTER UPDATE ON public.tasks
  FOR EACH ROW
  WHEN (
    OLD.title IS DISTINCT FROM NEW.title OR
    OLD.status IS DISTINCT FROM NEW.status OR
    OLD.due_date IS DISTINCT FROM NEW.due_date OR
    OLD.assigned_to IS DISTINCT FROM NEW.assigned_to OR
    OLD.priority IS DISTINCT FROM NEW.priority
  )
  EXECUTE FUNCTION private.notify_household_push();
