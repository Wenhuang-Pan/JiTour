import 'package:hive_flutter/hive_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:decimal/decimal.dart';
import '../models/account.dart';
import '../models/transaction.dart';
import '../utils/uuid_util.dart';
import 'database_service.dart';
import 'notification_bridge_service.dart';

class AccountService {
  static const _uuid = Uuid();

  static Box<Account> get box => DatabaseService.accounts;

  static Future<void> init() async {
    // 如果没有账户，创建默认账户
    if (box.isEmpty) {
      await _createDefaultAccounts();
    }
  }

  // 创建默认账户
  static Future<void> _createDefaultAccounts() async {
    final defaultAccounts = [
      Account(
        id: _uuid.v4(),
        name: '现金',
        iconName: '现金',
        colorValue: 0xFFFFB020,
        initialBalance: Decimal.zero,
        sortOrder: 0,
      ),
      Account(
        id: _uuid.v4(),
        name: '银行卡',
        iconName: '银行卡',
        colorValue: 0xFF2979FF,
        initialBalance: Decimal.zero,
        sortOrder: 1,
      ),
      Account(
        id: _uuid.v4(),
        name: '支付宝',
        iconName: '支付宝',
        colorValue: 0xFF00C853,
        initialBalance: Decimal.zero,
        sortOrder: 2,
      ),
      Account(
        id: _uuid.v4(),
        name: '微信',
        iconName: '微信',
        colorValue: 0xFF07C160,
        initialBalance: Decimal.zero,
        sortOrder: 3,
      ),
    ];

    for (final account in defaultAccounts) {
      await box.put(account.id, account);
    }
  }

  // 获取所有账户
  static List<Account> getAllAccounts() {
    final accounts = box.values.toList();
    accounts.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return accounts;
  }

  // 获取活跃账户
  static List<Account> getActiveAccounts() {
    return getAllAccounts().where((a) => a.isActive).toList();
  }

  // 根据ID获取账户
  static Account? getAccountById(String id) {
    try {
      return box.get(id);
    } catch (e) {
      return null;
    }
  }

  // 根据名称获取账户
  static Account? getAccountByName(String name) {
    try {
      return box.values.firstWhere((a) => a.name == name);
    } catch (e) {
      return null;
    }
  }

  // 创建账户
  static Future<Account> createAccount({
    required String name,
    required String iconName,
    required int colorValue,
    Decimal? initialBalance,
    AccountType type = AccountType.normal,
  }) async {
    final account = Account(
      id: _uuid.v4(),
      name: name,
      iconName: iconName,
      colorValue: colorValue,
      initialBalance: initialBalance ?? Decimal.zero,
      currentBalance: initialBalance ?? Decimal.zero,
      sortOrder: getAllAccounts().length,
      typeIndex: type.index,
    );

    await box.put(account.id, account);
    _syncAccountsToNative();
    return account;
  }

  // 更新账户
  static Future<Account> updateAccount(Account account) async {
    account.updatedAt = DateTime.now();
    await box.put(account.id, account);
    _syncAccountsToNative();
    return account;
  }

  // 删除账户（软删除）
  static Future<void> deleteAccount(String id) async {
    final account = getAccountById(id);
    if (account != null) {
      account.isActive = false;
      account.updatedAt = DateTime.now();
      await account.save();
      _syncAccountsToNative();
    }
  }

  // 永久删除账户
  static Future<void> permanentDeleteAccount(String id) async {
    await box.delete(id);
    _syncAccountsToNative();
  }

  /// 将最新活跃账户推送到原生悬浮窗缓存
  ///
  /// WHY: 账户增删改后若不重新推送，后台悬浮窗 Chip 仍是旧列表，
  /// 用户无法选择新建账户。fire-and-forget，失败仅打日志不影响主流程。
  static void _syncAccountsToNative() {
    final names = getActiveAccounts().map((a) => a.name).toList();
    NotificationBridgeService.pushAccounts(names);
  }

  // 更新账户余额
  static Future<void> updateAccountBalance(
      String accountId, Decimal newBalance) async {
    final account = getAccountById(accountId);
    if (account != null) {
      account.currentBalance = newBalance;
      await account.save();
    }
  }

  // 获取账户余额
  static Decimal getAccountBalance(String accountId) {
    final account = getAccountById(accountId);
    return account?.currentBalance ?? Decimal.zero;
  }

  /// 获取总资产余额（负债账户也直接相加，负余额自然抵扣）
  static Decimal getTotalBalance() {
    return getActiveAccounts()
        .fold(Decimal.zero, (sum, account) => sum + account.currentBalance);
  }

  /// 获取总资产（不含负债账户）
  ///
  /// WHY: 资产清单口径：净资产 = 总资产 - 总负债，
  /// 负债账户余额表示欠款金额，单独汇总展示
  static Decimal getTotalAssets() {
    return getActiveAccounts()
        .where((a) => !a.isLiability)
        .fold(Decimal.zero, (sum, account) => sum + account.currentBalance);
  }

  /// 获取总负债（负债账户余额之和）
  static Decimal getTotalLiabilities() {
    return getActiveAccounts()
        .where((a) => a.isLiability)
        .fold(Decimal.zero, (sum, account) => sum + account.currentBalance);
  }

  /// 获取净资产（总资产 - 总负债）
  static Decimal getNetAssets() {
    return getTotalAssets() - getTotalLiabilities();
  }

  /// 按类型分组获取活跃账户（key 为 AccountType）
  static Map<AccountType, List<Account>> getActiveAccountsByType() {
    final result = <AccountType, List<Account>>{};
    for (final account in getActiveAccounts()) {
      result.putIfAbsent(account.type, () => []).add(account);
    }
    return result;
  }

  // 账户间转账
  static Future<void> transfer({
    required String fromAccountId,
    required String toAccountId,
    required Decimal amount,
    String? note,
  }) async {
    final fromAccount = getAccountById(fromAccountId);
    final toAccount = getAccountById(toAccountId);

    if (fromAccount == null || toAccount == null) {
      throw Exception('账户不存在');
    }

    if (fromAccountId == toAccountId) {
      throw Exception('不能向同一账户转账');
    }

    if (amount <= Decimal.zero) {
      throw Exception('转账金额必须大于0');
    }

    if (fromAccount.currentBalance < amount) {
      throw Exception('余额不足');
    }

    // 更新余额
    fromAccount.currentBalance -= amount;
    toAccount.currentBalance += amount;

    await fromAccount.save();
    await toAccount.save();

    // WHY: 转账需要同时留下流水记录，否则账户详情/首页只看得到余额变化、
    // 看不到任何交易记录（用户反馈：转给资金账户后点进详情为空）。
    // 以 account=转出账户、account2=转入账户、category='转账' 标记为转账，
    // 统计与预算口径通过 Transaction.isTransfer 排除，避免虚增收支。
    final transferTransaction = Transaction(
      id: UuidUtil.generate(),
      amount: amount,
      isIncome: false,
      category: '转账',
      account: fromAccount.name,
      account2: toAccount.name,
      date: DateTime.now(),
      note: (note != null && note.isNotEmpty) ? note : null,
    );
    await DatabaseService.addTransaction(transferTransaction);
  }

  /// 编辑已有转账记录（金额/转出转入账户/备注）
  ///
  /// WHY: 转账流水生成后需要可编辑（用户反馈金额等要能直接修改）。
  /// 采用「先回滚旧转账、再应用新转账」的方式保证两个账户余额始终一致：
  /// 旧转出账户加回原金额、旧转入账户扣回原金额，新转出账户扣减、新转入账户增加，
  /// 最后原地更新交易记录（保留 id 与日期），不产生额外流水。
  ///
  /// @param transaction 已存在的转账交易（account=转出账户、account2=转入账户）
  /// @param fromAccountId 新的转出账户 ID
  /// @param toAccountId 新的转入账户 ID
  /// @param amount 新的转账金额，必须大于 0
  /// @param note 新备注，空串按 null 处理
  /// @return Future 完成余额与交易记录的持久化
  /// @throws Exception 交易不是转账、账户不存在、同账户转账、金额非法或余额不足
  static Future<void> updateTransfer({
    required Transaction transaction,
    required String fromAccountId,
    required String toAccountId,
    required Decimal amount,
    String? note,
  }) async {
    if (!transaction.isTransfer) {
      throw Exception('该记录不是转账');
    }
    final targetFrom = getAccountById(fromAccountId);
    final targetTo = getAccountById(toAccountId);
    if (targetFrom == null || targetTo == null) {
      throw Exception('账户不存在');
    }
    if (fromAccountId == toAccountId) {
      throw Exception('不能向同一账户转账');
    }
    if (amount <= Decimal.zero) {
      throw Exception('转账金额必须大于0');
    }

    final oldFrom = getAccountByName(transaction.account);
    final oldTo =
        getAccountByName(transaction.account2!);
    // WHY: 若新转出账户就是原转出账户，余额里已扣过旧转账金额，
    // 校验新金额时应把旧金额加回作为可用余额，否则改大金额会被误判余额不足
    final available = (oldFrom != null && oldFrom.id == targetFrom.id)
        ? targetFrom.currentBalance + transaction.amount
        : targetFrom.currentBalance;
    if (available < amount) {
      throw Exception('余额不足');
    }

    // 1) 回滚旧转账
    if (oldFrom != null) {
      oldFrom.currentBalance += transaction.amount;
      await updateAccount(oldFrom);
    }
    if (oldTo != null) {
      oldTo.currentBalance -= transaction.amount;
      await updateAccount(oldTo);
    }

    // 2) 应用新转账（重新读取，避免与上方是同一 Hive 实例时读到中间态）
    final fromAccount = getAccountById(fromAccountId)!;
    final toAccount = getAccountById(toAccountId)!;
    fromAccount.currentBalance -= amount;
    toAccount.currentBalance += amount;
    await updateAccount(fromAccount);
    await updateAccount(toAccount);

    // 3) 原地更新原交易记录，保留 id 与创建时间
    transaction.amount = amount;
    transaction.account = fromAccount.name;
    transaction.account2 = toAccount.name;
    transaction.note = (note != null && note.isNotEmpty) ? note : null;
    await DatabaseService.updateTransaction(transaction);
  }

  // 检查账户名称是否已存在
  static bool accountNameExists(String name, {String? excludeId}) {
    return box.values.any((a) =>
        a.name == name &&
        a.isActive &&
        (excludeId == null || a.id != excludeId));
  }

  // 导出所有账户
  static List<Map<String, dynamic>> exportAllAccounts() {
    return getAllAccounts().map((a) => a.toJson()).toList();
  }

  // 导入账户
  static Future<int> importAccounts(
    List<Map<String, dynamic>> dataList, {
    bool replaceExisting = false,
  }) async {
    int importedCount = 0;

    for (final data in dataList) {
      try {
        final account = Account.fromJson(data);

        // 检查是否已存在
        final existing = getAccountById(account.id);
        if (existing != null) {
          if (replaceExisting) {
            // 替换现有账户
            await box.put(account.id, account);
            importedCount++;
          }
        } else {
          // 添加新账户
          await box.put(account.id, account);
          importedCount++;
        }
      } catch (e) {
        // 跳过无效数据
        continue;
      }
    }

    // WHY: 批量导入绕过了 createAccount，需显式同步原生悬浮窗缓存
    if (importedCount > 0) {
      _syncAccountsToNative();
    }
    return importedCount;
  }
}
