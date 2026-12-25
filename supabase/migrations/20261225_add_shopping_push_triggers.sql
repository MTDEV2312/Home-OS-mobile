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
  ELSE
    target_household_id := NULLIF(new_row->>'household_id', '')::uuid;
    IF target_household_id IS NULL THEN
      RETURN NEW;
    END IF;

    actor := COALESCE(
      (select auth.uid()),
      CASE
        WHEN TG_OP = 'INSERT' THEN NULLIF(new_row->>'creator_id', '')::uuid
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

DROP TRIGGER IF EXISTS trg_shopping_lists_household_push_insert ON public.shopping_lists;
DROP TRIGGER IF EXISTS trg_shopping_lists_household_push_update ON public.shopping_lists;

CREATE TRIGGER trg_shopping_lists_household_push_insert
  AFTER INSERT ON public.shopping_lists
  FOR EACH ROW
  EXECUTE FUNCTION private.notify_household_push();

CREATE TRIGGER trg_shopping_lists_household_push_update
  AFTER UPDATE ON public.shopping_lists
  FOR EACH ROW
  WHEN (OLD.name IS DISTINCT FROM NEW.name)
  EXECUTE FUNCTION private.notify_household_push();

DROP TRIGGER IF EXISTS trg_shopping_list_items_household_push_insert ON public.shopping_list_items;
DROP TRIGGER IF EXISTS trg_shopping_list_items_household_push_update ON public.shopping_list_items;

CREATE TRIGGER trg_shopping_list_items_household_push_insert
  AFTER INSERT ON public.shopping_list_items
  FOR EACH ROW
  EXECUTE FUNCTION private.notify_household_push();

CREATE TRIGGER trg_shopping_list_items_household_push_update
  AFTER UPDATE ON public.shopping_list_items
  FOR EACH ROW
  WHEN (
    OLD.item_name IS DISTINCT FROM NEW.item_name OR
    OLD.quantity IS DISTINCT FROM NEW.quantity OR
    OLD.category IS DISTINCT FROM NEW.category OR
    OLD.is_purchased IS DISTINCT FROM NEW.is_purchased
  )
  EXECUTE FUNCTION private.notify_household_push();
