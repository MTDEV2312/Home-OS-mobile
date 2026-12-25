import test from 'node:test';
import assert from 'node:assert/strict';
import {
  dispatchHouseholdPush,
  type DispatchDependencies,
  type HouseholdPushEvent,
} from './dispatch.ts';

test('builds task create and update push notifications and sends only to other members of the same household excluding the acting member and other households', async () => {
  const sentMessages: Array<{
    token: string;
    title: string;
    body: string;
    data: Record<string, string>;
  }> = [];

  const memberRows = new Map<string, string[]>([
    ['hh-1', ['user-a', 'user-b']],
    ['hh-2', ['user-c']],
  ]);
  const tokensByUser = new Map<string, string[]>([
    ['user-a', ['tok-a']],
    ['user-b', ['tok-b-1', 'tok-b-1', 'tok-b-2']],
    ['user-c', ['tok-c']],
  ]);

  const deps: DispatchDependencies = {
    async getHouseholdMemberIds(householdId: string) {
      return memberRows.get(householdId) ?? [];
    },
    async getTokensForUsers(userIds: string[]) {
      return userIds.flatMap((uid) => tokensByUser.get(uid) ?? []);
    },
    async sendFcm(message) {
      sentMessages.push(message);
      return { ok: true, unregistered: false };
    },
    async deleteTokens() {},
  };

  // INSERT on tasks by user-a in hh-1
  const createEvent: HouseholdPushEvent = {
    table: 'tasks',
    event: 'INSERT',
    household_id: 'hh-1',
    actor_id: 'user-a',
    record: { id: 'task-1', title: 'Pagar gas', status: 'PENDING' },
  };
  const createResult = await dispatchHouseholdPush(createEvent, deps);
  assert.equal(createResult.sent, 2);
  assert.equal(createResult.skipped, false);
  assert.deepEqual(
    sentMessages.map((m) => m.token),
    ['tok-b-1', 'tok-b-2'],
  );
  assert.equal(sentMessages[0].title, 'Nueva tarea en tu hogar');
  assert.equal(sentMessages[0].body, 'Pagar gas');
  assert.equal(sentMessages[0].data.route, '/tasks');
  assert.equal(sentMessages[0].data.householdId, 'hh-1');

  // UPDATE transitioning status to COMPLETED
  sentMessages.length = 0;
  const completeEvent: HouseholdPushEvent = {
    table: 'tasks',
    event: 'UPDATE',
    household_id: 'hh-1',
    actor_id: 'user-a',
    record: { id: 'task-1', title: 'Pagar gas', status: 'COMPLETED' },
    old_record: { id: 'task-1', title: 'Pagar gas', status: 'PENDING' },
  };
  await dispatchHouseholdPush(completeEvent, deps);
  assert.equal(sentMessages.length, 2);
  assert.equal(sentMessages[0].title, 'Tarea completada');
  assert.equal(sentMessages[0].body, 'Pagar gas');
  assert.equal(sentMessages[0].data.route, '/tasks');

  // UPDATE changing title/due date
  sentMessages.length = 0;
  const updateEvent: HouseholdPushEvent = {
    table: 'tasks',
    event: 'UPDATE',
    household_id: 'hh-1',
    actor_id: 'user-a',
    record: { id: 'task-1', title: 'Pagar gas hoy', status: 'PENDING' },
    old_record: { id: 'task-1', title: 'Pagar gas', status: 'PENDING' },
  };
  await dispatchHouseholdPush(updateEvent, deps);
  assert.equal(sentMessages.length, 2);
  assert.equal(sentMessages[0].title, 'Tarea actualizada');
  assert.equal(sentMessages[0].body, 'Pagar gas hoy');

  // Unsupported table is skipped cleanly with zero sends
  sentMessages.length = 0;
  const unsupported = await dispatchHouseholdPush(
    {
      table: 'household_documents',
      event: 'INSERT',
      household_id: 'hh-1',
      actor_id: 'user-a',
      record: { title: 'Factura' },
    },
    deps,
  );
  assert.equal(unsupported.skipped, true);
  assert.equal(unsupported.sent, 0);
  assert.equal(sentMessages.length, 0);
});

test('prunes stale unregistered device tokens returned by FCM without blocking delivery to valid devices', async () => {
  const deliveredTokens: string[] = [];
  const deletedTokens: string[] = [];

  const deps: DispatchDependencies = {
    async getHouseholdMemberIds() {
      return ['user-a', 'user-b'];
    },
    async getTokensForUsers() {
      return ['tok-valid-1', 'tok-stale', 'tok-valid-2'];
    },
    async sendFcm(message) {
      if (message.token === 'tok-stale') {
        return { ok: false, unregistered: true, error: 'UNREGISTERED' };
      }
      deliveredTokens.push(message.token);
      return { ok: true, unregistered: false };
    },
    async deleteTokens(tokens: string[]) {
      deletedTokens.push(...tokens);
    },
  };

  const result = await dispatchHouseholdPush(
    {
      table: 'tasks',
      event: 'INSERT',
      household_id: 'hh-1',
      actor_id: 'user-a',
      record: { id: 'task-9', title: 'Lavar ropa', status: 'PENDING' },
    },
    deps,
  );

  assert.equal(result.skipped, false);
  assert.equal(result.sent, 2);
  assert.equal(result.pruned, 1);
  assert.deepEqual(deliveredTokens, ['tok-valid-1', 'tok-valid-2']);
  assert.deepEqual(deletedTokens, ['tok-stale']);
});

test('builds shopping list and shopping item push notifications (added, updated, purchased) targeting /shopping and sends only to other members of the same household', async () => {
  const sentMessages: Array<{
    token: string;
    title: string;
    body: string;
    data: Record<string, string>;
  }> = [];

  const deps: DispatchDependencies = {
    async getHouseholdMemberIds(householdId: string) {
      if (householdId === 'hh-1') return ['user-a', 'user-b'];
      return ['user-c'];
    },
    async getTokensForUsers(userIds: string[]) {
      const map = new Map<string, string[]>([
        ['user-a', ['tok-a']],
        ['user-b', ['tok-b']],
        ['user-c', ['tok-c']],
      ]);
      return userIds.flatMap((uid) => map.get(uid) ?? []);
    },
    async sendFcm(message) {
      sentMessages.push(message);
      return { ok: true, unregistered: false };
    },
    async deleteTokens() {},
  };

  // shopping_lists INSERT
  await dispatchHouseholdPush(
    {
      table: 'shopping_lists',
      event: 'INSERT',
      household_id: 'hh-1',
      actor_id: 'user-a',
      record: { id: 'list-1', name: 'Supermercado' },
    },
    deps,
  );
  assert.equal(sentMessages.length, 1);
  assert.equal(sentMessages[0].token, 'tok-b');
  assert.equal(sentMessages[0].title, 'Nueva lista de compras');
  assert.equal(sentMessages[0].body, 'Supermercado');
  assert.equal(sentMessages[0].data.route, '/shopping');
  assert.equal(sentMessages[0].data.module, 'shopping');

  // shopping_lists UPDATE
  sentMessages.length = 0;
  await dispatchHouseholdPush(
    {
      table: 'shopping_lists',
      event: 'UPDATE',
      household_id: 'hh-1',
      actor_id: 'user-a',
      record: { id: 'list-1', name: 'Supermercado semanal' },
      old_record: { id: 'list-1', name: 'Supermercado' },
    },
    deps,
  );
  assert.equal(sentMessages.length, 1);
  assert.equal(sentMessages[0].title, 'Lista de compras actualizada');
  assert.equal(sentMessages[0].body, 'Supermercado semanal');

  // shopping_list_items INSERT
  sentMessages.length = 0;
  await dispatchHouseholdPush(
    {
      table: 'shopping_list_items',
      event: 'INSERT',
      household_id: 'hh-1',
      actor_id: 'user-a',
      record: {
        id: 'item-1',
        item_name: 'Leche',
        quantity: '2 litros',
        is_purchased: false,
      },
    },
    deps,
  );
  assert.equal(sentMessages.length, 1);
  assert.equal(sentMessages[0].token, 'tok-b');
  assert.equal(sentMessages[0].title, 'Nuevo artículo en compras');
  assert.equal(sentMessages[0].body, 'Leche (2 litros)');
  assert.equal(sentMessages[0].data.route, '/shopping');

  // shopping_list_items UPDATE purchased
  sentMessages.length = 0;
  await dispatchHouseholdPush(
    {
      table: 'shopping_list_items',
      event: 'UPDATE',
      household_id: 'hh-1',
      actor_id: 'user-a',
      record: {
        id: 'item-1',
        item_name: 'Leche',
        quantity: '2 litros',
        is_purchased: true,
      },
      old_record: {
        id: 'item-1',
        item_name: 'Leche',
        quantity: '2 litros',
        is_purchased: false,
      },
    },
    deps,
  );
  assert.equal(sentMessages.length, 1);
  assert.equal(sentMessages[0].title, 'Artículo comprado');
  assert.equal(sentMessages[0].body, 'Leche (2 litros)');

  // shopping_list_items UPDATE quantity edit
  sentMessages.length = 0;
  await dispatchHouseholdPush(
    {
      table: 'shopping_list_items',
      event: 'UPDATE',
      household_id: 'hh-1',
      actor_id: 'user-a',
      record: {
        id: 'item-1',
        item_name: 'Leche',
        quantity: '3 litros',
        is_purchased: false,
      },
      old_record: {
        id: 'item-1',
        item_name: 'Leche',
        quantity: '2 litros',
        is_purchased: false,
      },
    },
    deps,
  );
  assert.equal(sentMessages.length, 1);
  assert.equal(sentMessages[0].title, 'Lista de compras actualizada');
  assert.equal(sentMessages[0].body, 'Leche (3 litros)');
});
