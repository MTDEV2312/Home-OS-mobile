import 'package:home_os_mobile/features/expenses/expense_gateway.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

/// Supabase-backed implementation of [ExpenseGateway].
class SupabaseExpenseGateway implements ExpenseGateway {
  const SupabaseExpenseGateway(this._client);

  final sb.SupabaseClient _client;

  @override
  Future<ExpensesData> getExpensesData(String householdId) async {
    final results = await Future.wait([
      _client
          .from('expenses')
          .select('*, expense_categories:category_id(name)')
          .eq('household_id', householdId)
          .order('date', ascending: false),
      _client.from('budgets').select('*').eq('household_id', householdId),
      _client
          .from('expense_categories')
          .select('*')
          .eq('household_id', householdId)
          .order('name', ascending: true),
    ]);

    final expenseRows = results[0] as List<dynamic>;
    final budgetRows = results[1] as List<dynamic>;
    final categoryRows = results[2] as List<dynamic>;

    return ExpensesData(
      expenses: [
        for (final raw in expenseRows)
          _parseExpense(Map<String, dynamic>.from(raw as Map)),
      ],
      budgets: [
        for (final raw in budgetRows)
          _parseBudget(Map<String, dynamic>.from(raw as Map)),
      ],
      categories: [
        for (final raw in categoryRows)
          _parseCategory(Map<String, dynamic>.from(raw as Map)),
      ],
    );
  }

  @override
  Future<ExpenseModel> createExpense({
    required String householdId,
    required CreateExpenseInput input,
  }) async {
    final row = await _client
        .from('expenses')
        .insert({
          'household_id': householdId,
          'payer_id': input.payerId,
          'category_id': input.categoryId,
          'amount': input.amount,
          'description': input.description,
          'date': input.date,
          'receipt_url': null,
        })
        .select('*, expense_categories:category_id(name)')
        .single();
    final parsed = _parseExpense(Map<String, dynamic>.from(row));
    if (parsed.categoryName == null && input.categoryName != null) {
      return parsed.copyWith(categoryName: input.categoryName);
    }
    return parsed;
  }

  @override
  Future<ExpenseModel> updateExpense({
    required String householdId,
    required String expenseId,
    required CreateExpenseInput input,
  }) async {
    final row = await _client
        .from('expenses')
        .update({
          'payer_id': input.payerId,
          'category_id': input.categoryId,
          'amount': input.amount,
          'description': input.description,
          'date': input.date,
        })
        .eq('household_id', householdId)
        .eq('id', expenseId)
        .select('*, expense_categories:category_id(name)')
        .single();
    final parsed = _parseExpense(Map<String, dynamic>.from(row));
    if (parsed.categoryName == null && input.categoryName != null) {
      return parsed.copyWith(categoryName: input.categoryName);
    }
    return parsed;
  }

  @override
  Future<void> deleteExpense({
    required String householdId,
    required String expenseId,
  }) async {
    await _client
        .from('expenses')
        .delete()
        .eq('household_id', householdId)
        .eq('id', expenseId);
  }

  @override
  Future<ExpenseBudgetModel> setMonthlyBudget({
    required String householdId,
    required double amount,
    required int year,
    required int month,
  }) async {
    final monthPrefix = '$year-${month.toString().padLeft(2, '0')}';
    final startDate = '$monthPrefix-01';
    final existingRows = await _client
        .from('budgets')
        .select('*')
        .eq('household_id', householdId);
    String? existingId;
    for (final raw in existingRows as List<dynamic>) {
      final map = Map<String, dynamic>.from(raw as Map);
      final period = (map['period'] ?? '') as String;
      final rowStart = (map['start_date'] ?? '') as String;
      if (period == 'MONTHLY' && rowStart.startsWith(monthPrefix)) {
        existingId = map['id'] as String;
        break;
      }
    }
    final row = existingId != null
        ? await _client
              .from('budgets')
              .update({'amount': amount})
              .eq('household_id', householdId)
              .eq('id', existingId)
              .select()
              .single()
        : await _client
              .from('budgets')
              .insert({
                'household_id': householdId,
                'amount': amount,
                'period': 'MONTHLY',
                'start_date': startDate,
                'category_id': null,
              })
              .select()
              .single();
    return _parseBudget(Map<String, dynamic>.from(row));
  }

  static ExpenseModel _parseExpense(Map<String, dynamic> map) {
    final createdAtRaw = map['created_at'] as String?;
    final category = map['expense_categories'];
    String? categoryName;
    if (category is Map) {
      categoryName = category['name'] as String?;
    }
    return ExpenseModel(
      id: map['id'] as String,
      householdId: (map['household_id'] ?? '') as String,
      description: (map['description'] ?? '') as String,
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      date: (map['date'] ?? createdAtRaw ?? '') as String,
      payerId: map['payer_id'] as String?,
      categoryId: map['category_id'] as String?,
      categoryName: categoryName,
      createdAt: createdAtRaw != null ? DateTime.tryParse(createdAtRaw) : null,
    );
  }

  static ExpenseBudgetModel _parseBudget(Map<String, dynamic> map) {
    return ExpenseBudgetModel(
      id: map['id'] as String,
      householdId: (map['household_id'] ?? '') as String,
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      period: (map['period'] ?? 'MONTHLY') as String,
      startDate: (map['start_date'] ?? '') as String,
    );
  }

  static ExpenseCategoryModel _parseCategory(Map<String, dynamic> map) {
    final createdAtRaw = map['created_at'] as String?;
    return ExpenseCategoryModel(
      id: map['id'] as String,
      householdId: (map['household_id'] ?? '') as String,
      name: (map['name'] ?? '') as String,
      icon: map['icon'] as String?,
      color: map['color'] as String?,
      createdAt: createdAtRaw != null ? DateTime.tryParse(createdAtRaw) : null,
    );
  }
}
