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

test('builds expense create and update push notifications targeting /expenses and sends only to other members of the same household', async () => {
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

  await dispatchHouseholdPush(
    {
      table: 'expenses',
      event: 'INSERT',
      household_id: 'hh-1',
      actor_id: 'user-a',
      record: {
        id: 'exp-1',
        description: 'Verdulería',
        amount: 45.5,
        date: '2026-06-10',
      },
    },
    deps,
  );
  assert.equal(sentMessages.length, 1);
  assert.equal(sentMessages[0].token, 'tok-b');
  assert.equal(sentMessages[0].title, 'Nuevo gasto en tu hogar');
  assert.equal(sentMessages[0].body, 'Verdulería — $45.50');
  assert.equal(sentMessages[0].data.route, '/expenses');
  assert.equal(sentMessages[0].data.module, 'expenses');

  sentMessages.length = 0;
  await dispatchHouseholdPush(
    {
      table: 'expenses',
      event: 'UPDATE',
      household_id: 'hh-1',
      actor_id: 'user-a',
      record: {
        id: 'exp-1',
        description: 'Verdulería central',
        amount: 50,
        date: '2026-06-10',
      },
      old_record: {
        id: 'exp-1',
        description: 'Verdulería',
        amount: 45.5,
        date: '2026-06-10',
      },
    },
    deps,
  );
  assert.equal(sentMessages.length, 1);
  assert.equal(sentMessages[0].token, 'tok-b');
  assert.equal(sentMessages[0].title, 'Gasto actualizado');
  assert.equal(sentMessages[0].body, 'Verdulería central — $50');
  assert.equal(sentMessages[0].data.route, '/expenses');
});

test('escalates to 80% warning or 100% exceeded budget push only when an expense crosses a new monthly threshold and falls back to normal expense alerts afterwards', async () => {
  const sentMessages: Array<{
    token: string;
    title: string;
    body: string;
    data: Record<string, string>;
  }> = [];
  let monthlySpent = 0;

  const deps: DispatchDependencies = {
    async getHouseholdMemberIds() {
      return ['user-a', 'user-b'];
    },
    async getTokensForUsers() {
      return ['tok-b'];
    },
    async getMonthlyBudgetSnapshot() {
      return { monthlySpent, monthlyBudget: 1000 };
    },
    async sendFcm(message) {
      sentMessages.push(message);
      return { ok: true, unregistered: false };
    },
    async deleteTokens() {},
  };

  // Case 1: crosses 80% (600 -> 850)
  monthlySpent = 850;
  await dispatchHouseholdPush(
    {
      table: 'expenses',
      event: 'INSERT',
      household_id: 'hh-1',
      actor_id: 'user-a',
      record: {
        id: 'e-1',
        description: 'Supermercado',
        amount: 250,
        date: '2026-06-10',
      },
    },
    deps,
  );
  assert.equal(sentMessages.at(-1)?.title, 'Presupuesto cerca del límite');
  assert.match(sentMessages.at(-1)?.body ?? '', /85%/);
  assert.equal(sentMessages.at(-1)?.data.alertType, 'budget_warning');

  // Case 2: already >=80% and still <100% (850 -> 900) -> no repeat warning
  monthlySpent = 900;
  await dispatchHouseholdPush(
    {
      table: 'expenses',
      event: 'INSERT',
      household_id: 'hh-1',
      actor_id: 'user-a',
      record: {
        id: 'e-2',
        description: 'Café',
        amount: 50,
        date: '2026-06-11',
      },
    },
    deps,
  );
  assert.equal(sentMessages.at(-1)?.title, 'Nuevo gasto en tu hogar');
  assert.equal(sentMessages.at(-1)?.data.alertType, undefined);

  // Case 3: jumps directly from <80% to >=100% (700 -> 1050) -> exceeded
  monthlySpent = 1050;
  await dispatchHouseholdPush(
    {
      table: 'expenses',
      event: 'INSERT',
      household_id: 'hh-1',
      actor_id: 'user-a',
      record: {
        id: 'e-3',
        description: 'Taller auto',
        amount: 350,
        date: '2026-06-12',
      },
    },
    deps,
  );
  assert.equal(sentMessages.at(-1)?.title, 'Presupuesto superado');
  assert.match(sentMessages.at(-1)?.body ?? '', /105%/);
  assert.equal(sentMessages.at(-1)?.data.alertType, 'budget_exceeded');

  // Case 4: already >=100% (1050 -> 1070) -> no repeat exceeded alert
  monthlySpent = 1070;
  await dispatchHouseholdPush(
    {
      table: 'expenses',
      event: 'INSERT',
      household_id: 'hh-1',
      actor_id: 'user-a',
      record: {
        id: 'e-4',
        description: 'Panadería',
        amount: 20,
        date: '2026-06-13',
      },
    },
    deps,
  );
  assert.equal(sentMessages.at(-1)?.title, 'Nuevo gasto en tu hogar');
  assert.equal(sentMessages.at(-1)?.data.alertType, undefined);
});

test('builds maintenance asset and service log push notifications targeting /maintenance and sends only to other members of the same household', async () => {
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

  // assets INSERT
  await dispatchHouseholdPush(
    {
      table: 'assets',
      event: 'INSERT',
      household_id: 'hh-1',
      actor_id: 'user-a',
      record: { id: 'asset-1', name: 'Caldera' },
    },
    deps,
  );
  assert.equal(sentMessages.length, 1);
  assert.equal(sentMessages[0].token, 'tok-b');
  assert.equal(sentMessages[0].title, 'Nuevo activo en mantenimiento');
  assert.equal(sentMessages[0].body, 'Caldera');
  assert.equal(sentMessages[0].data.route, '/maintenance');
  assert.equal(sentMessages[0].data.module, 'maintenance');

  // assets UPDATE
  sentMessages.length = 0;
  await dispatchHouseholdPush(
    {
      table: 'assets',
      event: 'UPDATE',
      household_id: 'hh-1',
      actor_id: 'user-a',
      record: { id: 'asset-1', name: 'Caldera principal' },
      old_record: { id: 'asset-1', name: 'Caldera' },
    },
    deps,
  );
  assert.equal(sentMessages.length, 1);
  assert.equal(sentMessages[0].title, 'Activo actualizado');
  assert.equal(sentMessages[0].body, 'Caldera principal');

  // maintenance_logs INSERT with parent asset_name
  sentMessages.length = 0;
  await dispatchHouseholdPush(
    {
      table: 'maintenance_logs',
      event: 'INSERT',
      household_id: 'hh-1',
      actor_id: 'user-a',
      record: {
        id: 'log-1',
        task_name: 'Revisión anual',
        asset_name: 'Caldera',
      },
    },
    deps,
  );
  assert.equal(sentMessages.length, 1);
  assert.equal(sentMessages[0].token, 'tok-b');
  assert.equal(sentMessages[0].title, 'Nuevo servicio registrado');
  assert.equal(sentMessages[0].body, 'Caldera: Revisión anual');
  assert.equal(sentMessages[0].data.route, '/maintenance');

  // maintenance_logs UPDATE with parent asset_name
  sentMessages.length = 0;
  await dispatchHouseholdPush(
    {
      table: 'maintenance_logs',
      event: 'UPDATE',
      household_id: 'hh-1',
      actor_id: 'user-a',
      record: {
        id: 'log-1',
        task_name: 'Cambio de quemador',
        asset_name: 'Caldera',
      },
      old_record: {
        id: 'log-1',
        task_name: 'Revisión anual',
        asset_name: 'Caldera',
      },
    },
    deps,
  );
  assert.equal(sentMessages.length, 1);
  assert.equal(sentMessages[0].title, 'Mantenimiento actualizado');
  assert.equal(sentMessages[0].body, 'Caldera: Cambio de quemador');

  // maintenance_logs INSERT without asset_name fallback
  sentMessages.length = 0;
  await dispatchHouseholdPush(
    {
      table: 'maintenance_logs',
      event: 'INSERT',
      household_id: 'hh-1',
      actor_id: 'user-a',
      record: { id: 'log-2', task_name: 'Limpieza general' },
    },
    deps,
  );
  assert.equal(sentMessages.length, 1);
  assert.equal(sentMessages[0].title, 'Nuevo servicio registrado');
  assert.equal(sentMessages[0].body, 'Limpieza general');
});

test('filters remote push recipients by each member notification category preference while still delivering to members who kept the category enabled', async () => {
  const sentMessages: Array<{
    token: string;
    title: string;
    body: string;
    data: Record<string, string>;
  }> = [];
  let tokenLookupCalls = 0;
  let prefsByUser: Record<
    string,
    {
      tasks?: boolean;
      expenses?: boolean;
      maintenance?: boolean;
      shopping?: boolean;
    }
  > = {
    'user-b': {
      tasks: false,
      expenses: true,
      maintenance: false,
      shopping: true,
    },
    'user-c': {
      tasks: true,
      expenses: false,
      maintenance: true,
      shopping: false,
    },
  };

  const deps: DispatchDependencies = {
    async getHouseholdMemberIds() {
      return ['user-a', 'user-b', 'user-c'];
    },
    async getUserNotificationPreferences(userIds: string[]) {
      const result: typeof prefsByUser = {};
      for (const uid of userIds) {
        if (prefsByUser[uid]) result[uid] = prefsByUser[uid];
      }
      return result;
    },
    async getTokensForUsers(userIds: string[]) {
      tokenLookupCalls += 1;
      const map = new Map<string, string[]>([
        ['user-a', ['tok-a']],
        ['user-b', ['tok-b']],
        ['user-c', ['tok-c']],
      ]);
      return userIds.flatMap((uid) => map.get(uid) ?? []);
    },
    async getMonthlyBudgetSnapshot() {
      return { monthlySpent: 850, monthlyBudget: 1000 };
    },
    async sendFcm(message) {
      sentMessages.push(message);
      return { ok: true, unregistered: false };
    },
    async deleteTokens() {},
  };

  // tasks -> only user-c
  await dispatchHouseholdPush(
    {
      table: 'tasks',
      event: 'INSERT',
      household_id: 'hh-1',
      actor_id: 'user-a',
      record: { id: 'task-1', title: 'Regar plantas', status: 'PENDING' },
    },
    deps,
  );
  assert.deepEqual(
    sentMessages.map((m) => m.token),
    ['tok-c'],
  );

  // expenses (crossing 80%) -> only user-b
  sentMessages.length = 0;
  await dispatchHouseholdPush(
    {
      table: 'expenses',
      event: 'INSERT',
      household_id: 'hh-1',
      actor_id: 'user-a',
      record: {
        id: 'exp-1',
        description: 'Supermercado',
        amount: 250,
        date: '2026-06-10',
      },
    },
    deps,
  );
  assert.deepEqual(
    sentMessages.map((m) => m.token),
    ['tok-b'],
  );

  // maintenance_logs -> only user-c
  sentMessages.length = 0;
  await dispatchHouseholdPush(
    {
      table: 'maintenance_logs',
      event: 'INSERT',
      household_id: 'hh-1',
      actor_id: 'user-a',
      record: { id: 'log-1', task_name: 'Limpiar filtro', asset_name: 'Aire' },
    },
    deps,
  );
  assert.deepEqual(
    sentMessages.map((m) => m.token),
    ['tok-c'],
  );

  // shopping_list_items -> only user-b
  sentMessages.length = 0;
  await dispatchHouseholdPush(
    {
      table: 'shopping_list_items',
      event: 'INSERT',
      household_id: 'hh-1',
      actor_id: 'user-a',
      record: { id: 'item-1', item_name: 'Pan', quantity: '1 kg' },
    },
    deps,
  );
  assert.deepEqual(
    sentMessages.map((m) => m.token),
    ['tok-b'],
  );

  // All recipients disabled tasks -> no token lookup, no FCM send
  sentMessages.length = 0;
  tokenLookupCalls = 0;
  prefsByUser = {
    'user-b': { tasks: false },
    'user-c': { tasks: false },
  };
  const noneResult = await dispatchHouseholdPush(
    {
      table: 'tasks',
      event: 'INSERT',
      household_id: 'hh-1',
      actor_id: 'user-a',
      record: { id: 'task-2', title: 'Ordenar', status: 'PENDING' },
    },
    deps,
  );
  assert.deepEqual(noneResult, { skipped: false, sent: 0, pruned: 0 });
  assert.equal(tokenLookupCalls, 0);
  assert.equal(sentMessages.length, 0);
});

test('applies default notification preferences (tasks, expenses, maintenance enabled; shopping disabled) when a recipient has no saved preferences or partial keys', async () => {
  const sentMessages: Array<{
    token: string;
    title: string;
    body: string;
    data: Record<string, string>;
  }> = [];
  let prefsByUser: Record<
    string,
    {
      tasks?: boolean;
      expenses?: boolean;
      maintenance?: boolean;
      shopping?: boolean;
    } | null
  > = {
    'user-b': null,
    'user-c': { shopping: true },
  };

  const deps: DispatchDependencies = {
    async getHouseholdMemberIds() {
      return ['user-a', 'user-b', 'user-c'];
    },
    async getUserNotificationPreferences(userIds: string[]) {
      const result: typeof prefsByUser = {};
      for (const uid of userIds) {
        if (uid in prefsByUser) result[uid] = prefsByUser[uid];
      }
      return result;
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

  // tasks, expenses, maintenance -> BOTH user-b and user-c
  await dispatchHouseholdPush(
    {
      table: 'tasks',
      event: 'INSERT',
      household_id: 'hh-1',
      actor_id: 'user-a',
      record: { id: 't-1', title: 'Lavar auto', status: 'PENDING' },
    },
    deps,
  );
  assert.deepEqual(
    sentMessages.map((m) => m.token),
    ['tok-b', 'tok-c'],
  );

  sentMessages.length = 0;
  await dispatchHouseholdPush(
    {
      table: 'expenses',
      event: 'INSERT',
      household_id: 'hh-1',
      actor_id: 'user-a',
      record: { id: 'e-1', description: 'Gas', amount: 30, date: '2026-06-10' },
    },
    deps,
  );
  assert.deepEqual(
    sentMessages.map((m) => m.token),
    ['tok-b', 'tok-c'],
  );

  sentMessages.length = 0;
  await dispatchHouseholdPush(
    {
      table: 'maintenance_logs',
      event: 'INSERT',
      household_id: 'hh-1',
      actor_id: 'user-a',
      record: { id: 'm-1', task_name: 'Revisar presión', asset_name: 'Caldera' },
    },
    deps,
  );
  assert.deepEqual(
    sentMessages.map((m) => m.token),
    ['tok-b', 'tok-c'],
  );

  // shopping_lists & shopping_list_items -> ONLY user-c (user-b defaults to false)
  sentMessages.length = 0;
  await dispatchHouseholdPush(
    {
      table: 'shopping_lists',
      event: 'INSERT',
      household_id: 'hh-1',
      actor_id: 'user-a',
      record: { id: 'l-1', name: 'Feria' },
    },
    deps,
  );
  assert.deepEqual(
    sentMessages.map((m) => m.token),
    ['tok-c'],
  );

  sentMessages.length = 0;
  await dispatchHouseholdPush(
    {
      table: 'shopping_list_items',
      event: 'INSERT',
      household_id: 'hh-1',
      actor_id: 'user-a',
      record: { id: 'i-1', item_name: 'Tomates' },
    },
    deps,
  );
  assert.deepEqual(
    sentMessages.map((m) => m.token),
    ['tok-c'],
  );

  // Once user-b enables shopping -> BOTH user-b and user-c
  sentMessages.length = 0;
  prefsByUser = {
    'user-b': { shopping: true },
    'user-c': { shopping: true },
  };
  await dispatchHouseholdPush(
    {
      table: 'shopping_list_items',
      event: 'INSERT',
      household_id: 'hh-1',
      actor_id: 'user-a',
      record: { id: 'i-2', item_name: 'Cebollas' },
    },
    deps,
  );
  assert.deepEqual(
    sentMessages.map((m) => m.token),
    ['tok-b', 'tok-c'],
  );
});

test('stops delivering remote pushes for a household once a member leaves it while continuing to deliver pushes for other households they still belong to', async () => {
  const sentMessages: Array<{
    token: string;
    title: string;
    body: string;
    data: Record<string, string>;
  }> = [];
  const memberships = new Map<string, string[]>([
    ['hh-1', ['user-a', 'user-b']],
    ['hh-2', ['user-b', 'user-c']],
  ]);

  const deps: DispatchDependencies = {
    async getHouseholdMemberIds(householdId: string) {
      return memberships.get(householdId) ?? [];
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

  // user-b leaves hh-1
  memberships.set('hh-1', ['user-a']);

  const leftResult = await dispatchHouseholdPush(
    {
      table: 'tasks',
      event: 'INSERT',
      household_id: 'hh-1',
      actor_id: 'user-a',
      record: { id: 't-1', title: 'Pagar gas', status: 'PENDING' },
    },
    deps,
  );
  assert.equal(leftResult.sent, 0);
  assert.deepEqual(sentMessages, []);

  const otherResult = await dispatchHouseholdPush(
    {
      table: 'tasks',
      event: 'INSERT',
      household_id: 'hh-2',
      actor_id: 'user-c',
      record: { id: 't-2', title: 'Comprar café', status: 'PENDING' },
    },
    deps,
  );
  assert.equal(otherResult.sent, 1);
  assert.deepEqual(
    sentMessages.map((m) => m.token),
    ['tok-b'],
  );
  assert.equal(sentMessages[0].data.householdId, 'hh-2');
});
