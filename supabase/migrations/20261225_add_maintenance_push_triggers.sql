CREATE OR REPLACE FUNCTION private.notify_household_push()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  webhook_url text;
  webhook_secret text;
  target_household_id uuid;
  parent_asset_name text;
  actor uuid;
  new_row jsonb;
  old_row jsonb;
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

  new_row := to_jsonb(NEW);
  old_row := CASE WHEN TG_OP = 'UPDATE' THEN to_jsonb(OLD) ELSE NULL END;

  IF TG_TABLE_NAME = 'shopping_list_items' THEN
    SELECT sl.household_id INTO target_household_id
    FROM public.shopping_lists sl
    WHERE sl.id = NULLIF(new_row->>'list_id', '')::uuid;

    IF target_household_id IS NULL THEN
      RETURN NEW;
    END IF;

    actor := COALESCE(
      (select auth.uid()),
      CASE
        WHEN TG_OP = 'INSERT' THEN NULLIF(new_row->>'added_by', '')::uuid
        WHEN (new_row->>'is_purchased')::boolean IS TRUE
          AND (old_row->>'is_purchased')::boolean IS DISTINCT FROM TRUE
          THEN NULLIF(new_row->>'purchased_by', '')::uuid
        ELSE NULL
      END
    );
  ELSIF TG_TABLE_NAME = 'maintenance_logs' THEN
    SELECT a.household_id, a.name INTO target_household_id, parent_asset_name
    FROM public.assets a
    WHERE a.id = NULLIF(new_row->>'asset_id', '')::uuid;

    IF target_household_id IS NULL THEN
      RETURN NEW;
    END IF;

    IF parent_asset_name IS NOT NULL THEN
      new_row := new_row || jsonb_build_object('asset_name', parent_asset_name);
    END IF;

    actor := COALESCE(
      (select auth.uid()),
      CASE
        WHEN TG_OP = 'INSERT' THEN NULLIF(new_row->>'created_by', '')::uuid
        ELSE NULL
      END
    );
  ELSE
    target_household_id := NULLIF(new_row->>'household_id', '')::uuid;
    IF target_household_id IS NULL THEN
      RETURN NEW;
    END IF;

    actor := COALESCE(
      (select auth.uid()),
      CASE
        WHEN TG_OP = 'INSERT' THEN COALESCE(
          NULLIF(new_row->>'creator_id', '')::uuid,
          NULLIF(new_row->>'payer_id', '')::uuid,
          NULLIF(new_row->>'created_by', '')::uuid
        )
        ELSE NULL
      END
    );
  END IF;

  payload := jsonb_build_object(
    'table', TG_TABLE_NAME,
    'event', TG_OP,
    'household_id', target_household_id,
    'actor_id', actor,
    'record', new_row,
    'old_record', old_row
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

DROP TRIGGER IF EXISTS trg_assets_household_push_insert ON public.assets;
DROP TRIGGER IF EXISTS trg_assets_household_push_update ON public.assets;

CREATE TRIGGER trg_assets_household_push_insert
  AFTER INSERT ON public.assets
  FOR EACH ROW
  EXECUTE FUNCTION private.notify_household_push();

CREATE TRIGGER trg_assets_household_push_update
  AFTER UPDATE ON public.assets
  FOR EACH ROW
  WHEN (
    OLD.name IS DISTINCT FROM NEW.name OR
    OLD.category IS DISTINCT FROM NEW.category OR
    OLD.location IS DISTINCT FROM NEW.location OR
    OLD.warranty_expiry IS DISTINCT FROM NEW.warranty_expiry
  )
  EXECUTE FUNCTION private.notify_household_push();

DROP TRIGGER IF EXISTS trg_maintenance_logs_household_push_insert ON public.maintenance_logs;
DROP TRIGGER IF EXISTS trg_maintenance_logs_household_push_update ON public.maintenance_logs;

CREATE TRIGGER trg_maintenance_logs_household_push_insert
  AFTER INSERT ON public.maintenance_logs
  FOR EACH ROW
  EXECUTE FUNCTION private.notify_household_push();

CREATE TRIGGER trg_maintenance_logs_household_push_update
  AFTER UPDATE ON public.maintenance_logs
  FOR EACH ROW
  WHEN (
    OLD.task_name IS DISTINCT FROM NEW.task_name OR
    OLD.service_date IS DISTINCT FROM NEW.service_date OR
    OLD.next_service_date IS DISTINCT FROM NEW.next_service_date OR
    OLD.cost IS DISTINCT FROM NEW.cost OR
    OLD.performed_by IS DISTINCT FROM NEW.performed_by
  )
  EXECUTE FUNCTION private.notify_household_push();
