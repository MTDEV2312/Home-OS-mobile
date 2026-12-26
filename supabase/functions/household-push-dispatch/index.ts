import 'jsr:@supabase/functions-js/edge-runtime.d.ts';
import { createClient } from 'jsr:@supabase/supabase-js@2';
import {
  dispatchHouseholdPush,
  type HouseholdPushEvent,
  type UserNotificationPreferences,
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
    async getUserNotificationPreferences(userIds: string[]) {
      const { data, error } = await adminClient.rpc(
        'get_users_notification_preferences',
        { target_user_ids: userIds },
      );
      if (error || !Array.isArray(data)) return {};
      const byUser: Record<string, UserNotificationPreferences> = {};
      for (const row of data) {
        const uid = String(row.user_id ?? '');
        const raw = row.notification_preferences;
        if (!uid || !raw || typeof raw !== 'object' || Array.isArray(raw)) {
          continue;
        }
        const record = raw as Record<string, unknown>;
        const parsed: UserNotificationPreferences = {};
        if (typeof record.tasks === 'boolean') parsed.tasks = record.tasks;
        if (typeof record.expenses === 'boolean') {
          parsed.expenses = record.expenses;
        }
        if (typeof record.maintenance === 'boolean') {
          parsed.maintenance = record.maintenance;
        }
        if (typeof record.shopping === 'boolean') {
          parsed.shopping = record.shopping;
        }
        byUser[uid] = parsed;
      }
      return byUser;
    },
    async getTokensForUsers(userIds: string[]) {
      const { data, error } = await adminClient
        .from('device_tokens')
        .select('token')
        .in('user_id', userIds);
      if (error || !data) return [];
      return data.map((row) => String(row.token));
    },
    async getMonthlyBudgetSnapshot(householdId: string, monthPrefix: string) {
      const [yearStr, monthStr] = monthPrefix.split('-');
      const year = Number(yearStr);
      const month = Number(monthStr);
      if (!Number.isInteger(year) || !Number.isInteger(month)) return null;
      const startDate = `${monthPrefix}-01`;
      const nextYear = month === 12 ? year + 1 : year;
      const nextMonth = month === 12 ? 1 : month + 1;
      const endDate = `${nextYear}-${String(nextMonth).padStart(2, '0')}-01`;

      const [expensesRes, budgetsRes] = await Promise.all([
        adminClient
          .from('expenses')
          .select('amount')
          .eq('household_id', householdId)
          .gte('date', startDate)
          .lt('date', endDate),
        adminClient
          .from('budgets')
          .select('amount, period, start_date')
          .eq('household_id', householdId),
      ]);
      if (expensesRes.error || budgetsRes.error) return null;

      const monthlySpent = (expensesRes.data ?? []).reduce(
        (sum, row) => sum + (Number(row.amount) || 0),
        0,
      );
      const budgets = budgetsRes.data ?? [];
      let monthlyBudget = 0;
      const exactMonthly = budgets.find(
        (b) =>
          String(b.period ?? '').toUpperCase() === 'MONTHLY' &&
          String(b.start_date ?? '').startsWith(monthPrefix),
      );
      if (exactMonthly) {
        monthlyBudget = Number(exactMonthly.amount) || 0;
      } else {
        const anyMonthly = budgets.find(
          (b) => String(b.period ?? '').toUpperCase() === 'MONTHLY',
        );
        monthlyBudget = anyMonthly
          ? Number(anyMonthly.amount) || 0
          : budgets.length > 0
            ? Number(budgets[0].amount) || 0
            : 0;
      }
      return { monthlySpent, monthlyBudget };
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
