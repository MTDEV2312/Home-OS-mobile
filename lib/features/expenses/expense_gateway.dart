import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Expense operation error with a user-facing message.
class ExpenseFailure implements Exception {
  const ExpenseFailure(this.message);

  final String message;
}

/// Default expense categories matching HomeOS web.
const defaultExpenseCategories = <String>[
  'Alimentación',
  'Vivienda',
  'Servicios',
  'Salud',
  'Mantenimiento',
  'Transporte',
  'Educación',
  'Ocio',
  'Otro',
];

const Object _unset = Object();

/// Expense category mirrored from Supabase `expense_categories` table.
class ExpenseCategoryModel {
  const ExpenseCategoryModel({
    required this.id,
    required this.householdId,
    required this.name,
    this.icon,
    this.color,
    this.createdAt,
  });

  final String id;
  final String householdId;
  final String name;
  final String? icon;
  final String? color;
  final DateTime? createdAt;
}

/// Expense entity mirrored from Supabase `expenses` table.
class ExpenseModel {
  const ExpenseModel({
    required this.id,
    required this.householdId,
    required this.description,
    required this.amount,
    required this.date,
    this.payerId,
    this.categoryId,
    this.categoryName,
    this.createdAt,
  });

  final String id;
  final String householdId;
  final String description;
  final double amount;
  final String date;
  final String? payerId;
  final String? categoryId;
  final String? categoryName;
  final DateTime? createdAt;

  ExpenseModel copyWith({
    String? id,
    String? description,
    double? amount,
    String? date,
    Object? payerId = _unset,
    Object? categoryId = _unset,
    Object? categoryName = _unset,
    Object? createdAt = _unset,
  }) {
    return ExpenseModel(
      id: id ?? this.id,
      householdId: householdId,
      description: description ?? this.description,
      amount: amount ?? this.amount,
      date: date ?? this.date,
      payerId: identical(payerId, _unset) ? this.payerId : payerId as String?,
      categoryId: identical(categoryId, _unset)
          ? this.categoryId
          : categoryId as String?,
      categoryName: identical(categoryName, _unset)
          ? this.categoryName
          : categoryName as String?,
      createdAt: identical(createdAt, _unset)
          ? this.createdAt
          : createdAt as DateTime?,
    );
  }
}

/// Budget entity mirrored from Supabase `budgets` table.
class ExpenseBudgetModel {
  const ExpenseBudgetModel({
    required this.id,
    required this.householdId,
    required this.amount,
    required this.period,
    required this.startDate,
  });

  final String id;
  final String householdId;
  final double amount;
  final String period;
  final String startDate;
}

/// Input payload for creating an expense record.
class CreateExpenseInput {
  const CreateExpenseInput({
    required this.amount,
    required this.description,
    required this.date,
    required this.payerId,
    this.categoryId,
    this.categoryName,
  });

  final double amount;
  final String description;
  final String date;
  final String payerId;
  final String? categoryId;
  final String? categoryName;
}

/// Combined expenses, budgets, and categories payload for a household.
class ExpensesData {
  const ExpensesData({
    this.expenses = const [],
    this.budgets = const [],
    this.categories = const [],
  });

  final List<ExpenseModel> expenses;
  final List<ExpenseBudgetModel> budgets;
  final List<ExpenseCategoryModel> categories;
}

/// Contract for fetching and managing household expenses.
abstract class ExpenseGateway {
  Future<ExpensesData> getExpensesData(String householdId);

  Future<ExpenseModel> createExpense({
    required String householdId,
    required CreateExpenseInput input,
  });

  Future<ExpenseModel> updateExpense({
    required String householdId,
    required String expenseId,
    required CreateExpenseInput input,
  });

  Future<void> deleteExpense({
    required String householdId,
    required String expenseId,
  });

  Future<ExpenseBudgetModel> setMonthlyBudget({
    required String householdId,
    required double amount,
    required int year,
    required int month,
  });
}

/// Safe empty gateway default for unrelated widget tests.
class EmptyExpenseGateway implements ExpenseGateway {
  const EmptyExpenseGateway();

  @override
  Future<ExpensesData> getExpensesData(String householdId) async {
    return const ExpensesData();
  }

  @override
  Future<ExpenseModel> createExpense({
    required String householdId,
    required CreateExpenseInput input,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<ExpenseModel> updateExpense({
    required String householdId,
    required String expenseId,
    required CreateExpenseInput input,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<void> deleteExpense({
    required String householdId,
    required String expenseId,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<ExpenseBudgetModel> setMonthlyBudget({
    required String householdId,
    required double amount,
    required int year,
    required int month,
  }) async {
    throw UnimplementedError();
  }
}

/// Provides the active [ExpenseGateway] implementation.
final expenseGatewayProvider = Provider<ExpenseGateway>(
  (ref) => const EmptyExpenseGateway(),
);
