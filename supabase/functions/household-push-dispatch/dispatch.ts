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

export type DispatchDependencies = {
  getHouseholdMemberIds: (householdId: string) => Promise<string[]>;
  getTokensForUsers: (userIds: string[]) => Promise<string[]>;
  sendFcm: (message: PushNotificationMessage) => Promise<FcmSendResult>;
  deleteTokens: (tokens: string[]) => Promise<void>;
};

export type DispatchResult = {
  skipped: boolean;
  sent: number;
  pruned: number;
};

export function buildNotificationForEvent(
  event: HouseholdPushEvent,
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

  return null;
}

export async function dispatchHouseholdPush(
  event: HouseholdPushEvent,
  deps: DispatchDependencies,
): Promise<DispatchResult> {
  const payload = buildNotificationForEvent(event);
  if (!payload) {
    return { skipped: true, sent: 0, pruned: 0 };
  }

  const memberIds = await deps.getHouseholdMemberIds(event.household_id);
  const recipientIds = memberIds.filter((uid) => uid !== event.actor_id);
  if (recipientIds.length === 0) {
    return { skipped: false, sent: 0, pruned: 0 };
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
