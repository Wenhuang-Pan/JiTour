import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:decimal/decimal.dart';
import 'package:jitu/services/account_service.dart';
import 'package:jitu/services/database_service.dart';

void main() {
  group('AccountService', () {
    late Directory tmpDir;

    setUp(() async {
      tmpDir = await Directory.systemTemp.createTemp('hive_test_');
      Hive.init(tmpDir.path);
      // WHY: 必须先由 DatabaseService 打开 box 并注册适配器，AccountService 才能访问
      await DatabaseService.init();
      await AccountService.box.clear();
    });

    tearDown(() async {
      await AccountService.box.clear();
      try {
        await Hive.close();
        tmpDir.delete(recursive: true);
      } catch (_) {}
    });

    group('createAccount', () {
      test('创建新账户', () async {
        final account = await AccountService.createAccount(
          name: '测试账户',
          iconName: '现金',
          colorValue: 0xFFFFB020,
          initialBalance: Decimal.parse('1000.0'),
        );

        expect(account.name, '测试账户');
        expect(account.iconName, '现金');
        expect(account.colorValue, 0xFFFFB020);
        expect(account.initialBalance, Decimal.parse('1000.0'));
        expect(account.currentBalance, Decimal.parse('1000.0'));
        expect(account.isActive, true);
        expect(account.id, isNotEmpty);
      });

      test('创建账户时自动分配sortOrder', () async {
        await AccountService.createAccount(
          name: '账户1',
          iconName: '现金',
          colorValue: 0xFFFFB020,
        );
        await AccountService.createAccount(
          name: '账户2',
          iconName: '银行卡',
          colorValue: 0xFF2979FF,
        );

        final accounts = AccountService.getAllAccounts();
        expect(accounts.length, 2);
        expect(accounts[0].sortOrder, 0);
        expect(accounts[1].sortOrder, 1);
      });
    });

    group('getAllAccounts', () {
      test('获取所有账户', () async {
        await AccountService.createAccount(
          name: '现金',
          iconName: '现金',
          colorValue: 0xFFFFB020,
        );
        await AccountService.createAccount(
          name: '银行卡',
          iconName: '银行卡',
          colorValue: 0xFF2979FF,
        );

        final accounts = AccountService.getAllAccounts();
        expect(accounts.length, 2);
        expect(accounts[0].name, '现金');
        expect(accounts[1].name, '银行卡');
      });

      test('账户按sortOrder排序', () async {
        await AccountService.createAccount(
          name: '账户B',
          iconName: '现金',
          colorValue: 0xFFFFB020,
        );
        await AccountService.createAccount(
          name: '账户A',
          iconName: '银行卡',
          colorValue: 0xFF2979FF,
        );

        final accounts = AccountService.getAllAccounts();
        expect(accounts[0].name, '账户B');
        expect(accounts[1].name, '账户A');
      });
    });

    group('getActiveAccounts', () {
      test('只获取活跃账户', () async {
        await AccountService.createAccount(
          name: '活跃账户',
          iconName: '现金',
          colorValue: 0xFFFFB020,
        );
        final inactiveAccount = await AccountService.createAccount(
          name: '非活跃账户',
          iconName: '银行卡',
          colorValue: 0xFF2979FF,
        );
        inactiveAccount.isActive = false;
        await inactiveAccount.save();

        final activeAccounts = AccountService.getActiveAccounts();
        expect(activeAccounts.length, 1);
        expect(activeAccounts[0].name, '活跃账户');
      });
    });

    group('getAccountById', () {
      test('根据ID获取账户', () async {
        final account = await AccountService.createAccount(
          name: '测试账户',
          iconName: '现金',
          colorValue: 0xFFFFB020,
        );

        final found = AccountService.getAccountById(account.id);
        expect(found, isNotNull);
        expect(found?.name, '测试账户');
      });

      test('获取不存在的账户返回null', () {
        final found = AccountService.getAccountById('nonexistent-id');
        expect(found, isNull);
      });
    });

    group('getAccountByName', () {
      test('根据名称获取账户', () async {
        await AccountService.createAccount(
          name: '银行卡',
          iconName: '银行卡',
          colorValue: 0xFF2979FF,
        );

        final found = AccountService.getAccountByName('银行卡');
        expect(found, isNotNull);
        expect(found?.name, '银行卡');
      });

      test('获取不存在的账户返回null', () {
        final found = AccountService.getAccountByName('不存在');
        expect(found, isNull);
      });
    });

    group('updateAccount', () {
      test('更新账户信息', () async {
        final account = await AccountService.createAccount(
          name: '旧名称',
          iconName: '现金',
          colorValue: 0xFFFFB020,
        );

        account.name = '新名称';
        account.iconName = '银行卡';
        final updated = await AccountService.updateAccount(account);

        expect(updated.name, '新名称');
        expect(updated.iconName, '银行卡');
        expect(updated.updatedAt.isAfter(account.createdAt), true);
      });
    });

    group('deleteAccount', () {
      test('软删除账户', () async {
        final account = await AccountService.createAccount(
          name: '待删除账户',
          iconName: '现金',
          colorValue: 0xFFFFB020,
        );

        await AccountService.deleteAccount(account.id);

        final deleted = AccountService.getAccountById(account.id);
        expect(deleted?.isActive, false);
        expect(deleted?.updatedAt.isAfter(account.createdAt), true);
      });
    });

    group('permanentDeleteAccount', () {
      test('永久删除账户', () async {
        final account = await AccountService.createAccount(
          name: '待删除账户',
          iconName: '现金',
          colorValue: 0xFFFFB020,
        );

        await AccountService.permanentDeleteAccount(account.id);

        final found = AccountService.getAccountById(account.id);
        expect(found, isNull);
      });
    });

    group('updateAccountBalance', () {
      test('更新账户余额', () async {
        final account = await AccountService.createAccount(
          name: '测试账户',
          iconName: '现金',
          colorValue: 0xFFFFB020,
          initialBalance: Decimal.parse('1000.0'),
        );

        await AccountService.updateAccountBalance(account.id, Decimal.parse('1500.0'));

        final updated = AccountService.getAccountById(account.id);
        expect(updated?.currentBalance, Decimal.parse('1500.0'));
      });
    });

    group('getAccountBalance', () {
      test('获取账户余额', () async {
        final account = await AccountService.createAccount(
          name: '测试账户',
          iconName: '现金',
          colorValue: 0xFFFFB020,
          initialBalance: Decimal.parse('500.0'),
        );

        final balance = AccountService.getAccountBalance(account.id);
        expect(balance, Decimal.parse('500.0'));
      });

      test('获取不存在账户的余额返回0', () {
        final balance = AccountService.getAccountBalance('nonexistent-id');
        expect(balance, Decimal.parse('0.0'));
      });
    });

    group('getTotalBalance', () {
      test('计算所有活跃账户的总余额', () async {
        await AccountService.createAccount(
          name: '账户1',
          iconName: '现金',
          colorValue: 0xFFFFB020,
          initialBalance: Decimal.parse('1000.0'),
        );
        await AccountService.createAccount(
          name: '账户2',
          iconName: '银行卡',
          colorValue: 0xFF2979FF,
          initialBalance: Decimal.parse('2000.0'),
        );
        final inactive = await AccountService.createAccount(
          name: '非活跃账户',
          iconName: '支付宝',
          colorValue: 0xFF00C853,
          initialBalance: Decimal.parse('500.0'),
        );
        inactive.isActive = false;
        await inactive.save();

        final total = AccountService.getTotalBalance();
        expect(total, Decimal.parse('3000.0'));
      });
    });

    group('transfer', () {
      test('账户间转账', () async {
        final fromAccount = await AccountService.createAccount(
          name: '转出账户',
          iconName: '现金',
          colorValue: 0xFFFFB020,
          initialBalance: Decimal.parse('1000.0'),
        );
        final toAccount = await AccountService.createAccount(
          name: '转入账户',
          iconName: '银行卡',
          colorValue: 0xFF2979FF,
          initialBalance: Decimal.parse('500.0'),
        );

        await AccountService.transfer(
          fromAccountId: fromAccount.id,
          toAccountId: toAccount.id,
          amount: Decimal.parse('300.0'),
        );

        expect(fromAccount.currentBalance, Decimal.parse('700.0'));
        expect(toAccount.currentBalance, Decimal.parse('800.0'));
      });

      test('转账会生成转账交易记录（account/account2 正确）', () async {
        await DatabaseService.transactions.clear();
        final fromAccount = await AccountService.createAccount(
          name: '转出账户',
          iconName: '现金',
          colorValue: 0xFFFFB020,
          initialBalance: Decimal.parse('1000.0'),
        );
        final toAccount = await AccountService.createAccount(
          name: '转入账户',
          iconName: '银行卡',
          colorValue: 0xFF2979FF,
          initialBalance: Decimal.parse('500.0'),
        );

        await AccountService.transfer(
          fromAccountId: fromAccount.id,
          toAccountId: toAccount.id,
          amount: Decimal.parse('300.0'),
          note: '转入资金账户',
        );

        final txs = DatabaseService.transactions.values.toList();
        expect(txs.length, 1);
        final tx = txs.first;
        expect(tx.isTransfer, isTrue);
        expect(tx.category, '转账');
        expect(tx.account, '转出账户');
        expect(tx.account2, '转入账户');
        expect(tx.amount, Decimal.parse('300.0'));
        expect(tx.note, '转入资金账户');
        expect(tx.isIncome, isFalse);
      });

      test('软删除/恢复转账交易双向回滚余额', () async {
        await DatabaseService.transactions.clear();
        final fromAccount = await AccountService.createAccount(
          name: '转出账户',
          iconName: '现金',
          colorValue: 0xFFFFB020,
          initialBalance: Decimal.parse('1000.0'),
        );
        final toAccount = await AccountService.createAccount(
          name: '转入账户',
          iconName: '银行卡',
          colorValue: 0xFF2979FF,
          initialBalance: Decimal.parse('500.0'),
        );
        await AccountService.transfer(
          fromAccountId: fromAccount.id,
          toAccountId: toAccount.id,
          amount: Decimal.parse('300.0'),
        );
        final tx = DatabaseService.transactions.values.first;

        await DatabaseService.softDeleteTransaction(tx.id);
        expect(AccountService.getAccountById(fromAccount.id)!.currentBalance,
            Decimal.parse('1000.0'));
        expect(AccountService.getAccountById(toAccount.id)!.currentBalance,
            Decimal.parse('500.0'));

        await DatabaseService.restoreTransaction(tx.id);
        expect(AccountService.getAccountById(fromAccount.id)!.currentBalance,
            Decimal.parse('700.0'));
        expect(AccountService.getAccountById(toAccount.id)!.currentBalance,
            Decimal.parse('800.0'));
      });

      test('编辑转账：修改金额与备注，余额按新金额更新', () async {
        await DatabaseService.transactions.clear();
        final fromAccount = await AccountService.createAccount(
          name: '转出账户',
          iconName: '现金',
          colorValue: 0xFFFFB020,
          initialBalance: Decimal.parse('1000.0'),
        );
        final toAccount = await AccountService.createAccount(
          name: '转入账户',
          iconName: '银行卡',
          colorValue: 0xFF2979FF,
          initialBalance: Decimal.parse('500.0'),
        );
        await AccountService.transfer(
          fromAccountId: fromAccount.id,
          toAccountId: toAccount.id,
          amount: Decimal.parse('300.0'),
        );
        final tx = DatabaseService.transactions.values.first;

        await AccountService.updateTransfer(
          transaction: tx,
          fromAccountId: fromAccount.id,
          toAccountId: toAccount.id,
          amount: Decimal.parse('500.0'),
          note: '修改了金额',
        );

        expect(AccountService.getAccountById(fromAccount.id)!.currentBalance,
            Decimal.parse('500.0'));
        expect(AccountService.getAccountById(toAccount.id)!.currentBalance,
            Decimal.parse('1000.0'));
        final updated = DatabaseService.getTransactionById(tx.id)!;
        expect(updated.amount, Decimal.parse('500.0'));
        expect(updated.note, '修改了金额');
        // 原地更新，不产生额外流水
        expect(DatabaseService.transactions.length, 1);
      });

      test('编辑转账：更换转入账户，旧账户回滚、新账户入账', () async {
        await DatabaseService.transactions.clear();
        final fromAccount = await AccountService.createAccount(
          name: '转出账户',
          iconName: '现金',
          colorValue: 0xFFFFB020,
          initialBalance: Decimal.parse('1000.0'),
        );
        final toAccount1 = await AccountService.createAccount(
          name: '转入账户1',
          iconName: '银行卡',
          colorValue: 0xFF2979FF,
          initialBalance: Decimal.parse('500.0'),
        );
        final toAccount2 = await AccountService.createAccount(
          name: '转入账户2',
          iconName: '银行卡',
          colorValue: 0xFF2979FF,
          initialBalance: Decimal.parse('200.0'),
        );
        await AccountService.transfer(
          fromAccountId: fromAccount.id,
          toAccountId: toAccount1.id,
          amount: Decimal.parse('300.0'),
        );
        final tx = DatabaseService.transactions.values.first;

        await AccountService.updateTransfer(
          transaction: tx,
          fromAccountId: fromAccount.id,
          toAccountId: toAccount2.id,
          amount: Decimal.parse('300.0'),
        );

        expect(AccountService.getAccountById(fromAccount.id)!.currentBalance,
            Decimal.parse('700.0'));
        expect(AccountService.getAccountById(toAccount1.id)!.currentBalance,
            Decimal.parse('500.0'));
        expect(AccountService.getAccountById(toAccount2.id)!.currentBalance,
            Decimal.parse('500.0'));
        expect(DatabaseService.getTransactionById(tx.id)!.account2, '转入账户2');
      });

      test('编辑转账：金额超出可用余额抛异常且不改动数据', () async {
        await DatabaseService.transactions.clear();
        final fromAccount = await AccountService.createAccount(
          name: '转出账户',
          iconName: '现金',
          colorValue: 0xFFFFB020,
          initialBalance: Decimal.parse('1000.0'),
        );
        final toAccount = await AccountService.createAccount(
          name: '转入账户',
          iconName: '银行卡',
          colorValue: 0xFF2979FF,
          initialBalance: Decimal.parse('500.0'),
        );
        await AccountService.transfer(
          fromAccountId: fromAccount.id,
          toAccountId: toAccount.id,
          amount: Decimal.parse('300.0'),
        );
        final tx = DatabaseService.transactions.values.first;

        await expectLater(
          () => AccountService.updateTransfer(
            transaction: tx,
            fromAccountId: fromAccount.id,
            toAccountId: toAccount.id,
            amount: Decimal.parse('1200.0'),
          ),
          throwsException,
        );
        expect(AccountService.getAccountById(fromAccount.id)!.currentBalance,
            Decimal.parse('700.0'));
        expect(AccountService.getAccountById(toAccount.id)!.currentBalance,
            Decimal.parse('800.0'));
        expect(DatabaseService.getTransactionById(tx.id)!.amount,
            Decimal.parse('300.0'));
      });

      test('转账金额必须大于0', () async {
        final fromAccount = await AccountService.createAccount(
          name: '转出账户',
          iconName: '现金',
          colorValue: 0xFFFFB020,
          initialBalance: Decimal.parse('1000.0'),
        );
        final toAccount = await AccountService.createAccount(
          name: '转入账户',
          iconName: '银行卡',
          colorValue: 0xFF2979FF,
          initialBalance: Decimal.parse('500.0'),
        );

        expect(
            () => AccountService.transfer(
                  fromAccountId: fromAccount.id,
                  toAccountId: toAccount.id,
                  amount: Decimal.parse('0.0'),
                ),
            throwsException);
      });

      test('余额不足时抛出异常', () async {
        final fromAccount = await AccountService.createAccount(
          name: '转出账户',
          iconName: '现金',
          colorValue: 0xFFFFB020,
          initialBalance: Decimal.parse('100.0'),
        );
        final toAccount = await AccountService.createAccount(
          name: '转入账户',
          iconName: '银行卡',
          colorValue: 0xFF2979FF,
          initialBalance: Decimal.parse('500.0'),
        );

        expect(
            () => AccountService.transfer(
                  fromAccountId: fromAccount.id,
                  toAccountId: toAccount.id,
                  amount: Decimal.parse('200.0'),
                ),
            throwsException);
      });

      test('账户不存在时抛出异常', () async {
        final fromAccount = await AccountService.createAccount(
          name: '转出账户',
          iconName: '现金',
          colorValue: 0xFFFFB020,
          initialBalance: Decimal.parse('1000.0'),
        );

        expect(
            () => AccountService.transfer(
                  fromAccountId: fromAccount.id,
                  toAccountId: 'nonexistent-id',
                  amount: Decimal.parse('100.0'),
                ),
            throwsException);
      });
    });

    group('accountNameExists', () {
      test('检查账户名称是否存在', () async {
        await AccountService.createAccount(
          name: '银行卡',
          iconName: '银行卡',
          colorValue: 0xFF2979FF,
        );

        expect(AccountService.accountNameExists('银行卡'), true);
        expect(AccountService.accountNameExists('不存在'), false);
      });

      test('排除指定ID检查', () async {
        final account = await AccountService.createAccount(
          name: '银行卡',
          iconName: '银行卡',
          colorValue: 0xFF2979FF,
        );

        expect(AccountService.accountNameExists('银行卡', excludeId: account.id),
            false);
      });
    });

    group('exportAllAccounts', () {
      test('导出所有账户为JSON', () async {
        await AccountService.createAccount(
          name: '现金',
          iconName: '现金',
          colorValue: 0xFFFFB020,
          initialBalance: Decimal.parse('100.0'),
        );

        final exported = AccountService.exportAllAccounts();
        expect(exported.length, 1);
        expect(exported[0]['name'], '现金');
        // WHY: v3 起金额以 Decimal 存储，JSON 导出为 String
        expect(exported[0]['initialBalance'], '100');
      });
    });

    group('importAccounts', () {
      test('导入新账户', () async {
        final data = [
          {
            'id': 'test-id-1',
            'name': '导入账户',
            'iconName': '现金',
            'colorValue': 0xFFFFB020,
            'initialBalance': 1000.0,
            'currentBalance': 1000.0,
            'isActive': true,
            'sortOrder': 0,
            'createdAt': DateTime.now().toIso8601String(),
            'updatedAt': DateTime.now().toIso8601String(),
          }
        ];

        final count = await AccountService.importAccounts(data);
        expect(count, 1);
        expect(AccountService.getAccountByName('导入账户'), isNotNull);
      });

      test('导入重复账户不替换', () async {
        final account = await AccountService.createAccount(
          name: '银行卡',
          iconName: '银行卡',
          colorValue: 0xFF2979FF,
        );

        final data = [
          {
            'id': account.id,
            'name': '银行卡',
            'iconName': '银行卡',
            'colorValue': 0xFF2979FF,
            'initialBalance': 2000.0,
            'currentBalance': 2000.0,
            'isActive': true,
            'sortOrder': 0,
            'createdAt': DateTime.now().toIso8601String(),
            'updatedAt': DateTime.now().toIso8601String(),
          }
        ];

        final count = await AccountService.importAccounts(data);
        expect(count, 0);
        expect(account.currentBalance, Decimal.parse('0.0'));
      });

      test('导入重复账户并替换', () async {
        final account = await AccountService.createAccount(
          name: '银行卡',
          iconName: '银行卡',
          colorValue: 0xFF2979FF,
        );

        final data = [
          {
            'id': account.id,
            'name': '银行卡',
            'iconName': '银行卡',
            'colorValue': 0xFF2979FF,
            'initialBalance': 2000.0,
            'currentBalance': 2000.0,
            'isActive': true,
            'sortOrder': 0,
            'createdAt': DateTime.now().toIso8601String(),
            'updatedAt': DateTime.now().toIso8601String(),
          }
        ];

        final count =
            await AccountService.importAccounts(data, replaceExisting: true);
        expect(count, 1);
        // WHY: 替换后 box 内为新实例，需重新读取，本地旧对象不会被更新
        final replaced = AccountService.getAccountById(account.id);
        expect(replaced?.currentBalance, Decimal.parse('2000.0'));
      });
    });
  });
}
