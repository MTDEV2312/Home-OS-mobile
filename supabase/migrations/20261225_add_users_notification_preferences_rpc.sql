CREATE OR REPLACE FUNCTION public.get_users_notification_preferences(
  target_user_ids uuid[]
)
RETURNS TABLE (
  user_id uuid,
  notification_preferences jsonb
)
LANGUAGE sql
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT
    u.id AS user_id,
    u.raw_user_meta_data -> 'notification_preferences' AS notification_preferences
  FROM auth.users u
  WHERE u.id = ANY(COALESCE(target_user_ids, ARRAY[]::uuid[]));
$$;

REVOKE ALL ON FUNCTION public.get_users_notification_preferences(uuid[])
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_users_notification_preferences(uuid[])
  TO service_role;
