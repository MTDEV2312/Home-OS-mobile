import 'jsr:@supabase/functions-js/edge-runtime.d.ts';
import { createClient } from 'jsr:@supabase/supabase-js@2';
import {
  dispatchHouseholdPush,
  type HouseholdPushEvent,
} from './dispatch.ts';
import {
  getGoogleAccessToken,
  sendFcmV1Message,
  type FirebaseServiceAccount,
} from './fcm.ts';

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json' },
  });
}

Deno.serve(async (req: Request) => {
  if (req.method !== 'POST') {
    return jsonResponse({ error: 'Method not allowed' }, 405);
  }

  const supabaseUrl = Deno.env.get('SUPABASE_URL');
  const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (!supabaseUrl || !serviceRoleKey) {
    return jsonResponse({ error: 'Missing Supabase runtime env vars' }, 500);
  }

  const adminClient = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const webhookSecret = req.headers.get('x-webhook-secret') ?? '';
  if (webhookSecret.trim().length === 0) {
    return jsonResponse({ error: 'Missing webhook secret' }, 401);
  }

  const { data: verified, error: verifyError } = await adminClient.rpc(
    'verify_push_webhook_secret',
    { candidate: webhookSecret },
  );
  if (verifyError || verified !== true) {
    return jsonResponse({ error: 'Unauthorized' }, 401);
  }

  let event: HouseholdPushEvent;
  try {
    event = (await req.json()) as HouseholdPushEvent;
  } catch {
    return jsonResponse({ error: 'Invalid JSON payload' }, 400);
  }

  if (!event.table || !event.event || !event.household_id) {
    return jsonResponse({ error: 'Missing required event fields' }, 400);
  }

  const rawServiceAccount = Deno.env.get('FIREBASE_SERVICE_ACCOUNT_JSON');
  if (!rawServiceAccount) {
    return jsonResponse(
      {
        skipped: true,
        reason: 'FIREBASE_SERVICE_ACCOUNT_JSON secret not configured',
      },
      200,
    );
  }

  let serviceAccount: FirebaseServiceAccount;
  try {
    serviceAccount = JSON.parse(rawServiceAccount) as FirebaseServiceAccount;
  } catch {
    return jsonResponse(
      { error: 'Invalid FIREBASE_SERVICE_ACCOUNT_JSON secret' },
      500,
    );
  }

  let accessToken: string | null = null;

  const result = await dispatchHouseholdPush(event, {
    async getHouseholdMemberIds(householdId: string) {
      const { data, error } = await adminClient
        .from('household_members')
        .select('user_id')
        .eq('household_id', householdId);
      if (error || !data) return [];
      return data.map((row) => String(row.user_id));
    },
    async getTokensForUsers(userIds: string[]) {
      const { data, error } = await adminClient
        .from('device_tokens')
        .select('token')
        .in('user_id', userIds);
      if (error || !data) return [];
      return data.map((row) => String(row.token));
    },
    async sendFcm(message) {
      if (!accessToken) {
        accessToken = await getGoogleAccessToken(serviceAccount);
      }
      return sendFcmV1Message(serviceAccount.project_id, accessToken, message);
    },
    async deleteTokens(tokens: string[]) {
      await adminClient.from('device_tokens').delete().in('token', tokens);
    },
  });

  return jsonResponse(result, 200);
});
