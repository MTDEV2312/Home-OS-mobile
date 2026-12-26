export type HouseholdPushEvent = {
  table: string;
  event: 'INSERT' | 'UPDATE' | 'DELETE';
  household_id: string;
  actor_id?: string | null;
  record?: Record<string, unknown> | null;
  old_record?: Record<string, unknown> | null;
};

export type PushNotificationMessage = {
  token: string;
  title: string;
  body: string;
  data: Record<string, string>;
};

export type FcmSendResult = {
  ok: boolean;
  unregistered: boolean;
  error?: string;
};

export type MonthlyBudgetSnapshot = {
  monthlySpent: number;
  monthlyBudget: number;
};

export type NotificationCategory =
  | 'tasks'
  | 'expenses'
  | 'maintenance'
  | 'shopping';

export type UserNotificationPreferences = Partial<
  Record<NotificationCategory, boolean>
>;

export type DispatchDependencies = {
  getHouseholdMemberIds: (householdId: string) => Promise<string[]>;
  getUserNotificationPreferences?: (
    userIds: string[],
  ) => Promise<Record<string, UserNotificationPreferences | null | undefined>>;
  getTokensForUsers: (userIds: string[]) => Promise<string[]>;
  getMonthlyBudgetSnapshot?: (
    householdId: string,
    monthPrefix: string,
  ) => Promise<MonthlyBudgetSnapshot | null>;
  sendFcm: (message: PushNotificationMessage) => Promise<FcmSendResult>;
  deleteTokens: (tokens: string[]) => Promise<void>;
};

const DEFAULT_NOTIFICATION_PREFERENCES: Record<NotificationCategory, boolean> = {
  tasks: true,
  expenses: true,
  maintenance: true,
  shopping: false,
};

function isCategoryEnabledForUser(
  category: string | undefined,
  prefs: UserNotificationPreferences | null | undefined,
): boolean {
  if (
    category !== 'tasks' &&
    category !== 'expenses' &&
    category !== 'maintenance' &&
    category !== 'shopping'
  ) {
    return true;
  }
  const value = prefs?.[category];
  return typeof value === 'boolean'
    ? value
    : DEFAULT_NOTIFICATION_PREFERENCES[category];
}

export type DispatchResult = {
  skipped: boolean;
  sent: number;
  pruned: number;
};

function formatExpenseAmount(amount: number): string {
  return Number.isInteger(amount) ? String(amount) : amount.toFixed(2);
}

function extractMonthPrefix(raw: unknown): string | null {
  if (typeof raw !== 'string') return null;
  const dateOnly = raw.trim().split('T')[0];
  const match = /^(\d{4}-\d{2})-\d{2}$/.exec(dateOnly);
  return match ? match[1] : null;
}

export function buildNotificationForEvent(
  event: HouseholdPushEvent,
  budgetSnapshot?: MonthlyBudgetSnapshot | null,
): { title: string; body: string; data: Record<string, string> } | null {
  if (event.table === 'tasks') {
    const record = event.record ?? {};
    const oldRecord = event.old_record ?? {};
    const rawTitle = typeof record.title === 'string' ? record.title.trim() : '';
    const taskTitle = rawTitle.length > 0 ? rawTitle : 'Tarea del hogar';
    const taskId = typeof record.id === 'string' ? record.id : '';
    const data: Record<string, string> = {
      route: '/tasks',
      householdId: event.household_id,
      module: 'tasks',
      event: event.event,
    };
    if (taskId.length > 0) {
      data.entityId = taskId;
    }

    if (event.event === 'INSERT') {
      return {
        title: 'Nueva tarea en tu hogar',
        body: taskTitle,
        data,
      };
    }

    if (event.event === 'UPDATE') {
      const nextStatus =
        typeof record.status === 'string' ? record.status.toUpperCase() : '';
      const prevStatus =
        typeof oldRecord.status === 'string'
          ? oldRecord.status.toUpperCase()
          : '';
      if (nextStatus === 'COMPLETED' && prevStatus !== 'COMPLETED') {
        return {
          title: 'Tarea completada',
          body: taskTitle,
          data,
        };
      }
      return {
        title: 'Tarea actualizada',
        body: taskTitle,
        data,
      };
    }
  }

  if (event.table === 'shopping_lists') {
    const record = event.record ?? {};
    const rawName = typeof record.name === 'string' ? record.name.trim() : '';
    const listName =
      rawName.length > 0 ? rawName : 'Se creó una nueva lista de compras.';
    const listId = typeof record.id === 'string' ? record.id : '';
    const data: Record<string, string> = {
      route: '/shopping',
      householdId: event.household_id,
      module: 'shopping',
      event: event.event,
    };
    if (listId.length > 0) {
      data.entityId = listId;
    }

    if (event.event === 'INSERT') {
      return {
        title: 'Nueva lista de compras',
        body: listName,
        data,
      };
    }

    if (event.event === 'UPDATE') {
      return {
        title: 'Lista de compras actualizada',
        body: rawName.length > 0 ? rawName : 'Se actualizó una lista de compras.',
        data,
      };
    }
  }

  if (event.table === 'shopping_list_items') {
    const record = event.record ?? {};
    const oldRecord = event.old_record ?? {};
    const rawName =
      typeof record.item_name === 'string' ? record.item_name.trim() : '';
    const baseName = rawName.length > 0 ? rawName : 'Artículo de compra';
    const rawQty =
      typeof record.quantity === 'string' ? record.quantity.trim() : '';
    const itemLabel = rawQty.length > 0 ? `${baseName} (${rawQty})` : baseName;
    const itemId = typeof record.id === 'string' ? record.id : '';
    const data: Record<string, string> = {
      route: '/shopping',
      householdId: event.household_id,
      module: 'shopping',
      event: event.event,
    };
    if (itemId.length > 0) {
      data.entityId = itemId;
    }

    if (event.event === 'INSERT') {
      return {
        title: 'Nuevo artículo en compras',
        body: itemLabel,
        data,
      };
    }

    if (event.event === 'UPDATE') {
      if (record.is_purchased === true && oldRecord.is_purchased !== true) {
        return {
          title: 'Artículo comprado',
          body: itemLabel,
          data,
        };
      }
      return {
        title: 'Lista de compras actualizada',
        body: itemLabel,
        data,
      };
    }
  }

  if (event.table === 'expenses') {
    const record = event.record ?? {};
    const oldRecord = event.old_record ?? {};
    const rawDesc =
      typeof record.description === 'string' ? record.description.trim() : '';
    const desc = rawDesc.length > 0 ? rawDesc : 'Gasto del hogar';
    const amount = Number(record.amount);
    const oldAmount = Number(oldRecord.amount ?? 0);
    const monthPrefix = extractMonthPrefix(record.date);
    const oldMonthPrefix = extractMonthPrefix(oldRecord.date);
    const expenseId = typeof record.id === 'string' ? record.id : '';
    const data: Record<string, string> = {
      route: '/expenses',
      householdId: event.household_id,
      module: 'expenses',
      event: event.event,
    };
    if (expenseId.length > 0) {
      data.entityId = expenseId;
    }

    if (
      budgetSnapshot &&
      budgetSnapshot.monthlyBudget > 0 &&
      Number.isFinite(amount) &&
      amount > 0
    ) {
      const delta =
        event.event === 'UPDATE' && oldMonthPrefix === monthPrefix
          ? amount - (Number.isFinite(oldAmount) ? oldAmount : 0)
          : amount;
      if (delta > 0) {
        const previousSpent = Math.max(0, budgetSnapshot.monthlySpent - delta);
        const prevRatio = previousSpent / budgetSnapshot.monthlyBudget;
        const currRatio =
          budgetSnapshot.monthlySpent / budgetSnapshot.monthlyBudget;
        const percent = Math.round(currRatio * 100);
        if (prevRatio < 1.0 && currRatio >= 1.0) {
          return {
            title: 'Presupuesto superado',
            body: `${desc} llevó el gasto mensual al ${percent}% del presupuesto.`,
            data: { ...data, alertType: 'budget_exceeded' },
          };
        }
        if (prevRatio < 0.8 && currRatio >= 0.8) {
          return {
            title: 'Presupuesto cerca del límite',
            body: `${desc} llevó el gasto mensual al ${percent}% del presupuesto.`,
            data: { ...data, alertType: 'budget_warning' },
          };
        }
      }
    }

    const body =
      Number.isFinite(amount) && amount > 0
        ? `${desc} — $${formatExpenseAmount(amount)}`
        : desc;

    if (event.event === 'INSERT') {
      return {
        title: 'Nuevo gasto en tu hogar',
        body,
        data,
      };
    }

    if (event.event === 'UPDATE') {
      return {
        title: 'Gasto actualizado',
        body,
        data,
      };
    }
  }

  if (event.table === 'assets') {
    const record = event.record ?? {};
    const rawName = typeof record.name === 'string' ? record.name.trim() : '';
    const assetName = rawName.length > 0 ? rawName : 'Activo del hogar';
    const assetId = typeof record.id === 'string' ? record.id : '';
    const data: Record<string, string> = {
      route: '/maintenance',
      householdId: event.household_id,
      module: 'maintenance',
      event: event.event,
    };
    if (assetId.length > 0) {
      data.entityId = assetId;
    }

    if (event.event === 'INSERT') {
      return {
        title: 'Nuevo activo en mantenimiento',
        body: assetName,
        data,
      };
    }

    if (event.event === 'UPDATE') {
      return {
        title: 'Activo actualizado',
        body: assetName,
        data,
      };
    }
  }

  if (event.table === 'maintenance_logs') {
    const record = event.record ?? {};
    const rawTask =
      typeof record.task_name === 'string' ? record.task_name.trim() : '';
    const taskName = rawTask.length > 0 ? rawTask : 'Servicio de mantenimiento';
    const rawAsset =
      typeof record.asset_name === 'string' ? record.asset_name.trim() : '';
    const body = rawAsset.length > 0 ? `${rawAsset}: ${taskName}` : taskName;
    const logId = typeof record.id === 'string' ? record.id : '';
    const data: Record<string, string> = {
      route: '/maintenance',
      householdId: event.household_id,
      module: 'maintenance',
      event: event.event,
    };
    if (logId.length > 0) {
      data.entityId = logId;
    }

    if (event.event === 'INSERT') {
      return {
        title: 'Nuevo servicio registrado',
        body,
        data,
      };
    }

    if (event.event === 'UPDATE') {
      return {
        title: 'Mantenimiento actualizado',
        body,
        data,
      };
    }
  }

  return null;
}

export async function dispatchHouseholdPush(
  event: HouseholdPushEvent,
  deps: DispatchDependencies,
): Promise<DispatchResult> {
  let budgetSnapshot: MonthlyBudgetSnapshot | null = null;
  if (event.table === 'expenses' && deps.getMonthlyBudgetSnapshot) {
    const monthPrefix = extractMonthPrefix(event.record?.date);
    if (monthPrefix) {
      budgetSnapshot = await deps.getMonthlyBudgetSnapshot(
        event.household_id,
        monthPrefix,
      );
    }
  }

  const payload = buildNotificationForEvent(event, budgetSnapshot);
  if (!payload) {
    return { skipped: true, sent: 0, pruned: 0 };
  }

  const memberIds = await deps.getHouseholdMemberIds(event.household_id);
  let recipientIds = memberIds.filter((uid) => uid !== event.actor_id);
  if (recipientIds.length === 0) {
    return { skipped: false, sent: 0, pruned: 0 };
  }

  if (deps.getUserNotificationPreferences) {
    const prefsByUser = await deps.getUserNotificationPreferences(recipientIds);
    recipientIds = recipientIds.filter((uid) =>
      isCategoryEnabledForUser(payload.data.module, prefsByUser[uid]),
    );
    if (recipientIds.length === 0) {
      return { skipped: false, sent: 0, pruned: 0 };
    }
  }

  const rawTokens = await deps.getTokensForUsers(recipientIds);
  const uniqueTokens = Array.from(
    new Set(rawTokens.map((t) => t.trim()).filter((t) => t.length > 0)),
  );
  if (uniqueTokens.length === 0) {
    return { skipped: false, sent: 0, pruned: 0 };
  }

  let sent = 0;
  const staleTokens: string[] = [];
  for (const token of uniqueTokens) {
    const result = await deps.sendFcm({
      token,
      title: payload.title,
      body: payload.body,
      data: payload.data,
    });
    if (result.ok) {
      sent += 1;
    } else if (result.unregistered) {
      staleTokens.push(token);
    }
  }

  if (staleTokens.length > 0) {
    await deps.deleteTokens(staleTokens);
  }

  return { skipped: false, sent, pruned: staleTokens.length };
}
