import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:decimal/decimal.dart';
import 'package:jitu/models/budget.dart';
import 'package:jitu/services/database_service.dart';
import 'package:jitu/utils/uuid_util.dart';

/// DatabaseService.carryOverBudgetsIfNeeded 月度预算继承模拟测试
///
/// WHY: 原实现把预算继承耦合在预算页 build 里，只有打开预算页才触发，
/// 导致新月份未打开预算页前当月预算为空（首页显示「未设置预算」）。
/// 修复后继承抽到服务层、App 启动即对当月执行。本测试守护继承的核心
/// 逻辑（继承、幂等不覆盖、跨月回溯、跨年、无历史不写），防止回归。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DatabaseService.carryOverBudgetsIfNeeded', () {
    late Directory tmpDir;

    setUp(() async {
      tmpDir = await Directory.systemTemp.createTemp('hive_budget_');
      Hive.init(tmpDir.path);
      await DatabaseService.init();
      await DatabaseService.budgets.clear();
    });

    tearDown(() async {
      try {
        await Hive.close();
        tmpDir.delete(recursive: true);
      } catch (_) {}
    });

    /// 写入一条预算
    Future<Budget> seedBudget({
      required int year,
      required int month,
      String category = '餐饮',
      String amount = '6000',
    }) async {
      final b = Budget(
        id: UuidUtil.generate(),
        category: category,
        amount: Decimal.parse(amount),
        year: year,
        month: month,
      );
      await DatabaseService.addBudget(b);
      return b;
    }

    test('当月无预算、上月有预算 → 继承金额与分类，year/month 指向当月', () async {
      final src = await seedBudget(year: 2026, month: 10, amount: '6000');

      await DatabaseService.carryOverBudgetsIfNeeded(2026, 11);

      final carried = DatabaseService.getBudgetsForMonth(2026, 11);
      expect(carried.length, 1);
      expect(carried.first.amount, Decimal.parse('6000'));
      expect(carried.first.category, '餐饮');
      expect(carried.first.year, 2026);
      expect(carried.first.month, 11);
      // WHY: 必须是新记录（新 id），不能覆盖/复用源月记录
      expect(carried.first.id, isNot(src.id));
      // 源月记录仍在
      expect(DatabaseService.getBudgetsForMonth(2026, 10).length, 1);
    });

    test('幂等：当月已有预算 → 不继承、不覆盖用户已设金额', () async {
      await seedBudget(year: 2026, month: 10, amount: '6000');
      await seedBudget(year: 2026, month: 11, amount: '5000');

      await DatabaseService.carryOverBudgetsIfNeeded(2026, 11);

      final current = DatabaseService.getBudgetsForMonth(2026, 11);
      expect(current.length, 1);
      expect(current.first.amount, Decimal.parse('5000'));
    });

    test('跨月回溯：中间隔了空月也继承最近的非空月', () async {
      // 3 月有预算，4、5 月空，6 月继承应取到 3 月
      await seedBudget(year: 2026, month: 3, amount: '6000');

      await DatabaseService.carryOverBudgetsIfNeeded(2026, 6);

      final carried = DatabaseService.getBudgetsForMonth(2026, 6);
      expect(carried.length, 1);
      expect(carried.first.amount, Decimal.parse('6000'));
      expect(carried.first.month, 6);
    });

    test('跨年继承：去年 12 月有预算，今年 1 月可继承', () async {
      await seedBudget(year: 2025, month: 12, amount: '6000');

      await DatabaseService.carryOverBudgetsIfNeeded(2026, 1);

      final carried = DatabaseService.getBudgetsForMonth(2026, 1);
      expect(carried.length, 1);
      expect(carried.first.amount, Decimal.parse('6000'));
      expect(carried.first.year, 2026);
      expect(carried.first.month, 1);
    });

    test('无任何历史预算 → 不写入任何记录', () async {
      await DatabaseService.carryOverBudgetsIfNeeded(2026, 11);

      expect(DatabaseService.getBudgetsForMonth(2026, 11), isEmpty);
      expect(DatabaseService.budgets.length, 0);
    });

    test('多分类预算全部继承', () async {
      await seedBudget(year: 2026, month: 10, category: '餐饮', amount: '2000');
      await seedBudget(year: 2026, month: 10, category: '交通', amount: '500');
      await seedBudget(year: 2026, month: 10, category: '__TOTAL__', amount: '6000');

      await DatabaseService.carryOverBudgetsIfNeeded(2026, 11);

      final carried = DatabaseService.getBudgetsForMonth(2026, 11);
      expect(carried.length, 3);
      final total = carried.fold(Decimal.zero, (s, b) => s + b.amount);
      // 2000 + 500 + 6000 = 8500
      expect(total, Decimal.parse('8500'));
    });
  });
}
