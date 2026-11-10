import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:decimal/decimal.dart';
import 'package:jitu/models/pending_transaction.dart';
import 'package:jitu/services/account_service.dart';
import 'package:jitu/services/category_service.dart';
import 'package:jitu/services/database_service.dart';
import 'package:jitu/services/overlay_result_service.dart';

/// OverlayResultService 悬浮窗确认记账模拟测试
///
/// WHY: 模拟原生 OverlayService 点「确认记账」后经 EventChannel/headless
/// 传入的事件数据，验证落库链路（创建 pending → 转正 → 余额联动 → 持久化）
/// 端到端可用。v3.4.1~v3.5.6 因 headless 数据目录错误导致确认记录丢失，
/// 本测试守护 Dart 侧链路，防止同类回归在 Dart 层发生。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('OverlayResultService.handle - confirm', () {
    late Directory tmpDir;

    setUp(() async {
      tmpDir = await Directory.systemTemp.createTemp('hive_overlay_');
      Hive.init(tmpDir.path);
      // WHY: 与生产环境一致——headless/主引擎都通过 DatabaseService.init
      // 打开全部 box；init 会 seed 默认分类与默认账户（现金等）
      await DatabaseService.init();
      await DatabaseService.transactions.clear();
      await DatabaseService.pendingTransactions.clear();
    });

    tearDown(() async {
      try {
        await Hive.close();
        tmpDir.delete(recursive: true);
      } catch (_) {}
    });

    /// 构造一条与原生侧结构一致的 confirm 事件
    ///
    /// WHY: 原生 StandardMessageCodec 传递的 amount 为 double、
    /// isIncome 为 bool、可空字段缺失即为 null，此处按真实结构构造
    Map<String, dynamic> buildConfirmEvent({
      required String category,
      required String account,
      double amount = 38.50,
      String merchant = '星巴克',
      String packageName = 'com.eg.android.AlipayGphone',
      bool isIncome = false,
    }) {
      return <String, dynamic>{
        'action': 'confirm',
        'amount': amount,
        'merchant': merchant,
        'packageName': packageName,
        'category': category,
        'account': account,
        'rawText': '你在$merchant消费了${amount.toStringAsFixed(2)}元',
        'isIncome': isIncome,
      };
    }

    test('支出确认：落库成功、pending 转正、余额扣减', () async {
      final category = CategoryService.getExpenseCategories().first.name;
      const accountName = '现金';
      final balanceBefore =
          AccountService.getAccountByName(accountName)!.currentBalance;

      final ok = await OverlayResultService.handle(
        buildConfirmEvent(category: category, account: accountName),
      );

      expect(ok, isTrue);
      // 正式交易已入库且字段正确
      expect(DatabaseService.transactions.length, 1);
      final tx = DatabaseService.transactions.values.first;
      expect(tx.amount, Decimal.parse('38.5'));
      expect(tx.isIncome, isFalse);
      expect(tx.category, category);
      expect(tx.account, accountName);
      // pending 记录已确认并关联正式交易
      expect(DatabaseService.pendingTransactions.length, 1);
      final pending = DatabaseService.pendingTransactions.values.first;
      expect(pending.status, PendingStatus.confirmed);
      expect(pending.confirmedTransactionId, tx.id);
      // 余额已扣减
      final balanceAfter =
          AccountService.getAccountByName(accountName)!.currentBalance;
      expect(balanceBefore - balanceAfter, Decimal.parse('38.5'));
    });

    test('收入确认：余额增加', () async {
      final category = CategoryService.getIncomeCategories().first.name;
      const accountName = '现金';
      final balanceBefore =
          AccountService.getAccountByName(accountName)!.currentBalance;

      final ok = await OverlayResultService.handle(
        buildConfirmEvent(
          category: category,
          account: accountName,
          amount: 100.0,
          merchant: '转账到账',
          packageName: 'com.tencent.mm',
          isIncome: true,
        ),
      );

      expect(ok, isTrue);
      final tx = DatabaseService.transactions.values.first;
      expect(tx.isIncome, isTrue);
      final balanceAfter =
          AccountService.getAccountByName(accountName)!.currentBalance;
      expect(balanceAfter - balanceBefore, Decimal.parse('100'));
    });

    test('Hive.close 后重新打开记录仍在（模拟 headless 销毁→下次启动）', () async {
      final category = CategoryService.getExpenseCategories().first.name;
      await OverlayResultService.handle(
        buildConfirmEvent(category: category, account: '现金'),
      );
      expect(DatabaseService.transactions.length, 1);
      final txId = DatabaseService.transactions.keys.first;

      // WHY: headless 引擎销毁前执行 Hive.close 强制 flush，
      // 此处模拟同一目录的关闭→重开完整周期
      await Hive.close();
      Hive.init(tmpDir.path);
      await DatabaseService.init();

      expect(DatabaseService.transactions.length, 1);
      final tx = DatabaseService.transactions.get(txId);
      expect(tx, isNotNull);
      expect(tx!.amount, Decimal.parse('38.5'));
      expect(tx.category, category);
      // 余额同样持久化
      final account = AccountService.getAccountByName('现金')!;
      expect(account.currentBalance, Decimal.parse('-38.5'));
    });

    test('分类为空：返回 false 且不产生任何记录', () async {
      final ok = await OverlayResultService.handle(
        buildConfirmEvent(category: '', account: '现金'),
      );
      expect(ok, isFalse);
      expect(DatabaseService.transactions, isEmpty);
      expect(DatabaseService.pendingTransactions, isEmpty);
    });

    test('账户为空：返回 false 且不产生任何记录', () async {
      final category = CategoryService.getExpenseCategories().first.name;
      final ok = await OverlayResultService.handle(
        buildConfirmEvent(category: category, account: ''),
      );
      expect(ok, isFalse);
      expect(DatabaseService.transactions, isEmpty);
      expect(DatabaseService.pendingTransactions, isEmpty);
    });

    test('金额为 0：返回 false 且不产生任何记录', () async {
      final category = CategoryService.getExpenseCategories().first.name;
      final ok = await OverlayResultService.handle(
        buildConfirmEvent(category: category, account: '现金', amount: 0.0),
      );
      expect(ok, isFalse);
      expect(DatabaseService.transactions, isEmpty);
      expect(DatabaseService.pendingTransactions, isEmpty);
    });

    test('账户名不存在时交易仍落库（余额跳过联动）', () async {
      final category = CategoryService.getExpenseCategories().first.name;
      final ok = await OverlayResultService.handle(
        buildConfirmEvent(category: category, account: '不存在的账户'),
      );
      // WHY: 原生侧账户 Chip 来自缓存，极端情况下缓存账户已被删除，
      // 交易必须落库（不丢数据），仅跳过余额联动
      expect(ok, isTrue);
      expect(DatabaseService.transactions.length, 1);
    });
  });
}
