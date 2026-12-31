// WHY: 仅引入 debugPrint，避免 foundation 的 Category 注解与模型类冲突
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:hive_flutter/hive_flutter.dart';
import 'package:decimal/decimal.dart';
import '../models/transaction.dart';
import '../models/budget.dart';
import '../models/category.dart';
import '../models/account.dart';
import '../models/tag.dart';
import '../models/savings_goal.dart';
import '../models/debt.dart';
import '../models/recurring_transaction.dart';
import '../models/pending_transaction.dart';
import '../models/transaction_template.dart';
import '../utils/decimal_util.dart';
import '../utils/uuid_util.dart';
import 'category_service.dart';
import 'account_service.dart';
import 'tag_service.dart';
import 'savings_goal_service.dart';

class DatabaseService {
  static const String _transactionBoxName = 'transactions';
  static const String _budgetBoxName = 'budgets';
  static const String _accountBoxName = 'accounts';
  static const String _tagBoxName = 'tags';
  static const String _savingsGoalBoxName = 'savings_goals';
  static const String _categoryBoxName = 'categories';
  static const String _debtBoxName = 'debts';
  static const String _recurringTransactionBoxName = 'recurring_transactions';
  static const String _locationBoxName = 'locations';
  static const String _transactionTemplateBoxName = 'transaction_templates';
  // WHY: 支付通知自动记账相关 box
  static const String _pendingTransactionBoxName = 'pending_transactions';
  static const String _merchantCategoryMapBoxName = 'merchant_category_map';
  static const String _autoAccountingPrefsBoxName = 'auto_accounting_prefs';
  // WHY: AI 助手配置 box（API Key 等敏感信息，不硬编码）
  static const String _aiConfigBoxName = 'ai_config';
  static late Box<Transaction> _transactionBox;
  static late Box<Budget> _budgetBox;
  static late Box<Account> _accountBox;
  static late Box<Tag> _tagBox;
  static late Box<SavingsGoal> _savingsGoalBox;
  static late Box<Category> _categoryBox;
  static late Box<Debt> _debtBox;
  static late Box<RecurringTransaction> _recurringTransactionBox;
  static late Box<Map<String, dynamic>> _locationBox;
  static late Box<TransactionTemplate> _transactionTemplateBox;
  // WHY: 待确认交易、商户学习表、自动记账偏好
  static late Box<PendingTransaction> _pendingTransactionBox;
  static late Box<String> _merchantCategoryMapBox;
  static late Box<dynamic> _autoAccountingPrefsBox;
  // WHY: AI 助手配置（API Key），Box<String> 存储字符串
  static late Box<String> _aiConfigBox;

  static Future<void> init() async {
    if (!Hive.isAdapterRegistered(0)) {
      Hive.registerAdapter(TransactionAdapter());
    }
    if (!Hive.isAdapterRegistered(1)) {
      Hive.registerAdapter(BudgetAdapter());
    }
    if (!Hive.isAdapterRegistered(2)) {
      Hive.registerAdapter(CategoryAdapter());
    }
    if (!Hive.isAdapterRegistered(3)) {
      Hive.registerAdapter(AccountAdapter());
    }
    if (!Hive.isAdapterRegistered(4)) {
      Hive.registerAdapter(TagAdapter());
    }
    if (!Hive.isAdapterRegistered(5)) {
      Hive.registerAdapter(SavingsGoalAdapter());
    }
    if (!Hive.isAdapterRegistered(6)) {
      Hive.registerAdapter(DebtAdapter());
    }
    if (!Hive.isAdapterRegistered(7)) {
      Hive.registerAdapter(RecurringTransactionAdapter());
    }
    // WHY: 注册支付通知自动记账相关 adapter，typeId 8/9/10
    if (!Hive.isAdapterRegistered(8)) {
      Hive.registerAdapter(PendingTransactionAdapter());
    }
    if (!Hive.isAdapterRegistered(9)) {
      Hive.registerAdapter(PaymentSourceAdapter());
    }
    if (!Hive.isAdapterRegistered(10)) {
      Hive.registerAdapter(PendingStatusAdapter());
    }
    // WHY: 账单模板 adapter（typeId 11），v3.2.0 新增
    if (!Hive.isAdapterRegistered(11)) {
      Hive.registerAdapter(TransactionTemplateAdapter());
    }
    // WHY: Decimal 类型适配器（typeId 100），将金额序列化为 String 存储，避免浮点误差
    if (!Hive.isAdapterRegistered(100)) {
      Hive.registerAdapter(DecimalAdapter());
    }

    _transactionBox = await Hive.openBox<Transaction>(_transactionBoxName);
    _budgetBox = await Hive.openBox<Budget>(_budgetBoxName);
    _accountBox = await Hive.openBox<Account>(_accountBoxName);
    _tagBox = await Hive.openBox<Tag>(_tagBoxName);
    _savingsGoalBox = await Hive.openBox<SavingsGoal>(_savingsGoalBoxName);
    _categoryBox = await Hive.openBox<Category>(_categoryBoxName);
    _debtBox = await Hive.openBox<Debt>(_debtBoxName);
    _recurringTransactionBox =
        await Hive.openBox<RecurringTransaction>(_recurringTransactionBoxName);
    _locationBox = await Hive.openBox<Map<String, dynamic>>(_locationBoxName);
    _transactionTemplateBox =
        await Hive.openBox<TransactionTemplate>(_transactionTemplateBoxName);
    // WHY: 打开支付通知自动记账相关 box
    _pendingTransactionBox =
        await Hive.openBox<PendingTransaction>(_pendingTransactionBoxName);
    _merchantCategoryMapBox =
        await Hive.openBox<String>(_merchantCategoryMapBoxName);
    _autoAccountingPrefsBox =
        await Hive.openBox<dynamic>(_autoAccountingPrefsBoxName);
    // WHY: 打开 AI 助手配置 box
    _aiConfigBox = await Hive.openBox<String>(_aiConfigBoxName);

    // 初始化分类服务
    await CategoryService.init();

    // 初始化账户服务
    await AccountService.init();

    // 初始化标签服务
    await TagService.init();

    // 初始化储蓄目标服务
    await SavingsGoalService.init();
  }

  static Box<Transaction> get transactions => _transactionBox;
  static Box<Budget> get budgets => _budgetBox;
  static Box<Account> get accounts => _accountBox;
  static Box<Tag> get tags => _tagBox;
  static Box<SavingsGoal> get savingsGoals => _savingsGoalBox;
  static Box<Category> get categories => _categoryBox;
  static Box<Debt> get debts => _debtBox;
  static Box<RecurringTransaction> get recurringTransactions =>
      _recurringTransactionBox;
  static Box<Map<String, dynamic>> get locations => _locationBox;
  static Box<TransactionTemplate> get transactionTemplates =>
      _transactionTemplateBox;
  // WHY: 支付通知自动记账相关 box getter
  static Box<PendingTransaction> get pendingTransactions =>
      _pendingTransactionBox;
  static Box<String> get merchantCategoryMap => _merchantCategoryMapBox;
  static Box<dynamic> get autoAccountingPrefs => _autoAccountingPrefsBox;
  // WHY: AI 助手配置 getter
  static Box<String> get aiConfig => _aiConfigBox;

  static Future<void> addTransaction(Transaction transaction) async {
    await _transactionBox.put(transaction.id, transaction);
  }

  /// 更新交易（编辑模式使用）
  ///
  /// @param transaction 已修改的交易对象，id 必须已存在
  /// @return Future 完成持久化
  static Future<void> updateTransaction(Transaction transaction) async {
    await _transactionBox.put(transaction.id, transaction);
  }

  /// 按 ID 获取交易
  ///
  /// @param id 交易 ID
  /// @return 找到返回 Transaction，否则 null
  static Transaction? getTransactionById(String id) {
    return _transactionBox.get(id);
  }

  static Future<void> deleteTransaction(String id) async {
    await _transactionBox.delete(id);
  }

  // WHY: 回收站保留时长，逾期交易在 App 启动时被物理清除
  static const Duration recycleBinRetention = Duration(days: 30);

  /// 软删除交易（移入回收站），并回滚该交易对账户余额的影响
  ///
  /// @param id 交易 ID
  /// @return true 表示已执行软删除；false 表示交易不存在或已在回收站中
  /// @throws 不抛异常，余额联动失败仅记录日志
  static Future<bool> softDeleteTransaction(String id) async {
    final transaction = _transactionBox.get(id);
    if (transaction == null || transaction.isDeleted) return false;
    // WHY: 先落删除状态再动余额。若中途崩溃，最坏仅漏回滚余额，
    // 交易已进回收站可恢复；不会出现"余额已回滚但交易仍可见"的反向不一致
    transaction.softDelete();
    await _rollbackBalance(transaction);
    return true;
  }

  /// 从回收站恢复交易，并重新应用该交易对账户余额的影响
  ///
  /// @param id 交易 ID
  /// @return true 表示已恢复；false 表示交易不存在或未被删除
  /// @throws 不抛异常，余额联动失败仅记录日志
  static Future<bool> restoreTransaction(String id) async {
    final transaction = _transactionBox.get(id);
    if (transaction == null || !transaction.isDeleted) return false;
    // WHY: 与软删除对称，先落恢复状态再动余额，保证幂等可重试
    transaction.restore();
    await _applyBalance(transaction);
    return true;
  }

  /// 永久删除交易（物理删除，不可恢复）
  ///
  /// WHY: 余额在软删除时已回滚，永久删除不再联动，避免重复回滚
  ///
  /// @param id 交易 ID
  /// @return Future 完成持久化
  /// @throws 不抛异常
  static Future<void> permanentDeleteTransaction(String id) async {
    await _transactionBox.delete(id);
  }

  /// 获取回收站中的交易（按删除时间倒序）
  ///
  /// @return 已软删除的交易列表，最新删除的在前
  static List<Transaction> getDeletedTransactions() {
    // O(n log n)：过滤后按删除时间排序
    return _transactionBox.values.where((t) => t.isDeleted).toList()
      ..sort((a, b) => b.deletedAt!.compareTo(a.deletedAt!));
  }

  /// 物理清除超过回收站保留时长的交易
  ///
  /// @return 本次清除的交易数量
  /// @throws 不抛异常
  static Future<int> purgeExpiredDeletedTransactions() async {
    final cutoff = DateTime.now().subtract(recycleBinRetention);
    // O(n)：全量扫描一次，回收站数据量小可接受
    final expired = _transactionBox.values
        .where((t) => t.isDeleted && t.deletedAt!.isBefore(cutoff))
        .toList();
    for (final t in expired) {
      await _transactionBox.delete(t.id);
    }
    if (expired.isNotEmpty) {
      debugPrint('[RecycleBin] 清理过期交易 ${expired.length} 条');
    }
    return expired.length;
  }

  // 回滚交易对账户余额的影响：支出加回、收入扣回；转账则双向回滚
  static Future<void> _rollbackBalance(Transaction transaction) async {
    if (transaction.isTransfer) {
      // WHY: 转账由转出账户扣减、转入账户增加；回滚时反向操作，
      // 两个账户都要联动，否则只改一边会凭空多出/少掉资金
      await _adjustAccountBalance(transaction.account, transaction.amount);
      await _adjustAccountBalance(transaction.account2, -transaction.amount);
      return;
    }
    await _adjustAccountBalance(
      transaction.account,
      transaction.isIncome ? -transaction.amount : transaction.amount,
    );
  }

  // 重新应用交易对账户余额的影响：收入加回、支出扣回；转账则双向应用
  static Future<void> _applyBalance(Transaction transaction) async {
    if (transaction.isTransfer) {
      await _adjustAccountBalance(transaction.account, -transaction.amount);
      await _adjustAccountBalance(transaction.account2, transaction.amount);
      return;
    }
    await _adjustAccountBalance(
      transaction.account,
      transaction.isIncome ? transaction.amount : -transaction.amount,
    );
  }

  /// 按账户名调整余额（找不到账户时跳过并记录日志）
  ///
  /// @param accountName 账户名称
  /// @param delta 余额变化量（正数增加、负数减少）
  /// @return Future 完成持久化
  static Future<void> _adjustAccountBalance(
      String? accountName, Decimal delta) async {
    if (accountName == null || accountName.isEmpty) return;
    final account = AccountService.getAccountByName(accountName);
    if (account == null) {
      // WHY: 账户可能已删除或改名，交易仍正常进回收站，余额跳过联动
      debugPrint('[RecycleBin] 余额联动跳过: 账户不存在 "$accountName"');
      return;
    }
    account.currentBalance += delta;
    await AccountService.updateAccount(account);
  }

  static List<Transaction> getAllTransactions() {
    return _transactionBox.values.where((t) => !t.isDeleted).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
  }

  static List<Transaction> getTransactionsInRange(
      DateTime startDate, DateTime endDate) {
    return _transactionBox.values
        .where((t) =>
            !t.isDeleted &&
            t.date.isAfter(startDate.subtract(const Duration(days: 1))) &&
            t.date.isBefore(endDate.add(const Duration(days: 1))))
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));
  }

  static Future<void> addBudget(Budget budget) async {
    await _budgetBox.put(budget.id, budget);
  }

  static Future<void> updateBudget(Budget budget) async {
    await _budgetBox.put(budget.id, budget);
  }

  static Future<void> deleteBudget(String id) async {
    await _budgetBox.delete(id);
  }

  static List<Budget> getBudgetsForMonth(int year, int month) {
    return _budgetBox.values
        .where((b) => b.year == year && b.month == month)
        .toList();
  }

  static Budget? getBudgetForCategory(String category, int year, int month) {
    try {
      return _budgetBox.values.firstWhere(
        (b) => b.category == category && b.year == year && b.month == month,
      );
    } catch (e) {
      return null;
    }
  }

  /// 确保指定月份有预算：若当月无任何预算记录，则从最近的有预算月份继承
  ///
  /// WHY: 原实现把继承逻辑写在预算页 build 里，只有用户打开预算页才触发，
  /// 导致新月份在未打开预算页前当月预算为空——首页预算卡片显示「未设置预算」、
  /// 月度统计不计入预算，必须手动进一次预算页才生效（v3.5.x 用户反馈）。
  /// 抽到服务层后，App 启动时即对当月调用，保证新月自动继承生效。
  ///
  /// 仅在目标月无任何预算记录时继承，不覆盖用户已设置的预算。
  /// 从目标月往前递推，最多回溯 12 个月找最近的非空月份作为数据源。
  ///
  /// @param year 目标年份
  /// @param month 目标月份
  /// @return Future 完成继承持久化；当月已有预算或无历史预算时不做任何写入
  static Future<void> carryOverBudgetsIfNeeded(int year, int month) async {
    // 目标月已有预算则不继承（幂等，避免 post-frame/重复启动时重复写入）
    if (getBudgetsForMonth(year, month).isNotEmpty) return;

    // WHY: 向前查找最近的有预算的月份，最多回溯 12 个月
    List<Budget> sourceBudgets = <Budget>[];
    DateTime probe = DateTime(year, month, 1);
    for (int i = 1; i <= 12; i++) {
      probe = DateTime(probe.year, probe.month - 1, 1);
      final found = getBudgetsForMonth(probe.year, probe.month);
      if (found.isNotEmpty) {
        sourceBudgets = found;
        break;
      }
    }

    if (sourceBudgets.isEmpty) return;

    // WHY: 复制源月预算并设置为目标月份，使用新 ID 避免覆盖原记录
    for (final b in sourceBudgets) {
      final carried = Budget(
        id: UuidUtil.generate(),
        category: b.category,
        amount: b.amount,
        year: year,
        month: month,
      );
      await _budgetBox.put(carried.id, carried);
    }
  }
}
