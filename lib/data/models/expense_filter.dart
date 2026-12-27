/// Sort order options for expense lists.
enum ExpenseSort {
  newest,
  oldest,
  highestAmount,
  lowestAmount;

  String get labelAr {
    switch (this) {
      case ExpenseSort.newest:
        return 'الأحدث أولاً';
      case ExpenseSort.oldest:
        return 'الأقدم أولاً';
      case ExpenseSort.highestAmount:
        return 'الأعلى مبلغاً';
      case ExpenseSort.lowestAmount:
        return 'الأقل مبلغاً';
    }
  }
}

/// Active search, category, amount, custom date, and sort criteria.
class ExpenseFilter {
  const ExpenseFilter({
    this.searchQuery = '',
    this.categoryIds = const <int>{},
    this.minAmount,
    this.maxAmount,
    this.customStartDate,
    this.customEndDate,
    this.sort = ExpenseSort.newest,
  });

  final String searchQuery;
  final Set<int> categoryIds;
  final double? minAmount;
  final double? maxAmount;

  /// Inclusive custom start day (overrides the period bar when set).
  final DateTime? customStartDate;

  /// Inclusive custom end day (overrides the period bar when set).
  final DateTime? customEndDate;

  final ExpenseSort sort;

  bool get hasCustomDateRange =>
      customStartDate != null || customEndDate != null;

  bool get hasActiveFilters =>
      categoryIds.isNotEmpty ||
      minAmount != null ||
      maxAmount != null ||
      hasCustomDateRange ||
      sort != ExpenseSort.newest;

  bool get hasAnyCriteria => hasActiveFilters || searchQuery.trim().isNotEmpty;

  int get activeFilterCount {
    var count = 0;
    if (categoryIds.isNotEmpty) count += categoryIds.length;
    if (minAmount != null || maxAmount != null) count += 1;
    if (hasCustomDateRange) count += 1;
    if (sort != ExpenseSort.newest) count += 1;
    return count;
  }

  ExpenseFilter copyWith({
    String? searchQuery,
    Set<int>? categoryIds,
    double? minAmount,
    bool clearMinAmount = false,
    double? maxAmount,
    bool clearMaxAmount = false,
    DateTime? customStartDate,
    bool clearCustomStartDate = false,
    DateTime? customEndDate,
    bool clearCustomEndDate = false,
    ExpenseSort? sort,
  }) {
    return ExpenseFilter(
      searchQuery: searchQuery ?? this.searchQuery,
      categoryIds: categoryIds ?? this.categoryIds,
      minAmount: clearMinAmount ? null : (minAmount ?? this.minAmount),
      maxAmount: clearMaxAmount ? null : (maxAmount ?? this.maxAmount),
      customStartDate:
          clearCustomStartDate ? null : (customStartDate ?? this.customStartDate),
      customEndDate:
          clearCustomEndDate ? null : (customEndDate ?? this.customEndDate),
      sort: sort ?? this.sort,
    );
  }

  ExpenseFilter cleared({bool keepSearch = false}) {
    return ExpenseFilter(
      searchQuery: keepSearch ? searchQuery : '',
    );
  }
}
