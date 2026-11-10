import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:path_provider/path_provider.dart';
import '../models/pending_transaction.dart';
import '../models/transaction.dart';
import 'account_service.dart';
import 'database_service.dart';

/// Headless 落库遗留数据恢复服务
///
/// WHY: v3.4.1~v3.5.6 的 headless 引擎把 Hive 数据目录误指到
/// `getDir("app_flutter")`（磁盘落点 `app_app_flutter/`），而主库使用
/// path_provider documents（落点 `app_flutter/`）。期间悬浮窗确认的
/// 交易全部写进了平行数据库，主 app 读不到、补录队列又已被排空，
/// 表现为"点了确认但没记录"（v3.5.7 修复路径）。
/// 本服务在启动时把遗留在错误目录中的交易一次性迁回主库并补齐余额联动，
/// 完成后删除遗留目录；目录不存在时零开销跳过，迁移幂等。
class HeadlessDataRecoveryService {
  HeadlessDataRecoveryService._();

  /// 遗留目录名（headless 路径 bug 的实际磁盘落点）
  static const String _legacyDirName = 'app_app_flutter';

  /// 检查并迁移 headless 遗留数据
  ///
  /// WHY: 必须在 [DatabaseService.init] 之后调用——读取遗留 box 需要
  /// 适配器已注册，写入主库 box 需要其已打开。
  ///
  /// @return Future 迁移完成（无论是否有遗留数据）
  static Future<void> recoverIfNeeded() async {
    if (kIsWeb) return;
    try {
      final docsDir = await getApplicationDocumentsDirectory();
      final legacyDir =
          Directory('${docsDir.parent.path}/$_legacyDirName');
      final legacyTxFile = File('${legacyDir.path}/transactions.hive');
      if (!legacyTxFile.existsSync()) return;

      debugPrint('[Recovery] 发现 headless 遗留数据，开始迁移: ${legacyDir.path}');
      final recoveryDir =
          await Directory.systemTemp.createTemp('jitu_recovery_');
      try {
        final txCount = await _recoverTransactions(legacyDir, recoveryDir);
        final pendingCount = await _recoverPendings(legacyDir, recoveryDir);
        final merchantCount = await _recoverMerchantMap(legacyDir, recoveryDir);
        debugPrint('[Recovery] 迁移完成: $txCount 笔交易, '
            '$pendingCount 条待确认记录, $merchantCount 条商户映射');
      } finally {
        try {
          await recoveryDir.delete(recursive: true);
        } catch (_) {
          // WHY: 临时目录删除失败由系统清理，不影响迁移结果
        }
      }

      // WHY: 迁移完成后删除遗留目录，避免下次启动重复扫描；
      // 删除失败不致命——containsKey 幂等保证不会重复记账/重复扣款
      try {
        await legacyDir.delete(recursive: true);
      } catch (e) {
        debugPrint('[Recovery] 遗留目录删除失败（下次启动重试）: $e');
      }
    } catch (e) {
      // WHY: 恢复失败不影响主流程，仅记录日志
      debugPrint('[Recovery] 遗留数据恢复异常: $e');
    }
  }

  /// 打开遗留目录中指定 box 的副本
  ///
  /// WHY: Hive 按 box 名定位文件且同名 box 全局唯一——主库同名 box
  /// 已打开时直接以原名打开会返回主库 box。必须先把 .hive 文件拷贝
  /// 改名，再以独立 box 名打开读取。
  ///
  /// @param legacyDir 遗留数据目录
  /// @param recoveryDir 临时恢复目录
  /// @param fileName 原 box 文件名（不含扩展名）
  /// @param copyName 副本 box 名（同时是副本文件名）
  /// @return 打开的只读用途 box；原文件不存在返回 null
  static Future<Box<T>?> _openLegacyBox<T>(
    Directory legacyDir,
    Directory recoveryDir,
    String fileName,
    String copyName,
  ) async {
    final src = File('${legacyDir.path}/$fileName.hive');
    if (!src.existsSync()) return null;
    final copy = File('${recoveryDir.path}/$copyName.hive');
    await src.copy(copy.path);
    return Hive.openBox<T>(copyName, path: recoveryDir.path);
  }

  /// 迁移正式交易，并补齐账户余额联动
  ///
  /// WHY: headless 当时把余额增减写在了错误目录的账户 box 上，
  /// 主库账户从未联动过这些交易；迁移交易时必须同步修正主库余额，
  /// 否则用户会看到"交易回来了但余额虚高"。
  static Future<int> _recoverTransactions(
      Directory legacyDir, Directory recoveryDir) async {
    final box = await _openLegacyBox<Transaction>(
        legacyDir, recoveryDir, 'transactions', 'legacy_transactions');
    if (box == null) return 0;
    try {
      var migrated = 0;
      for (final tx in box.values) {
        // WHY: 已删除（回收站）交易不迁移——主库从未有过它及其余额影响，
        // 两边都不动恰好保持一致
        if (tx.isDeleted) continue;
        if (DatabaseService.transactions.containsKey(tx.id)) continue;
        // WHY: 深拷贝而非直接 put 原对象——原对象的 HiveObject 内部引用
        // 指向遗留 box，直接入库后调 save() 会操作已关闭的 box
        final restored = Transaction(
          id: tx.id,
          amount: tx.amount,
          isIncome: tx.isIncome,
          category: tx.category,
          account: tx.account,
          date: tx.date,
          note: tx.note,
          deletedAt: tx.deletedAt,
          tags: tx.tags,
          subCategory: tx.subCategory,
          currency: tx.currency,
          account2: tx.account2,
          isReimbursed: tx.isReimbursed,
          fee: tx.fee,
          coupon: tx.coupon,
          locationName: tx.locationName,
          latitude: tx.latitude,
          longitude: tx.longitude,
        );
        await DatabaseService.transactions.put(restored.id, restored);
        // 补齐余额联动：收入加回、支出扣回（与正常记账不变量一致）
        final account = AccountService.getAccountByName(tx.account);
        if (account != null) {
          if (tx.isIncome) {
            account.currentBalance += tx.amount;
          } else {
            account.currentBalance -= tx.amount;
          }
          await AccountService.updateAccount(account);
        } else {
          debugPrint('[Recovery] 余额联动跳过: 账户不存在 "${tx.account}", '
              'transactionId=${tx.id}');
        }
        migrated++;
      }
      return migrated;
    } finally {
      await box.close();
    }
  }

  /// 迁移待确认记录（审计痕迹，多为 confirmed 状态）
  static Future<int> _recoverPendings(
      Directory legacyDir, Directory recoveryDir) async {
    final box = await _openLegacyBox<PendingTransaction>(legacyDir,
        recoveryDir, 'pending_transactions', 'legacy_pending_transactions');
    if (box == null) return 0;
    try {
      var migrated = 0;
      for (final pt in box.values) {
        if (DatabaseService.pendingTransactions.containsKey(pt.id)) continue;
        final restored = PendingTransaction(
          id: pt.id,
          amount: pt.amount,
          source: pt.source,
          paymentTime: pt.paymentTime,
          rawText: pt.rawText,
          merchant: pt.merchant,
          inferredCategory: pt.inferredCategory,
          confidence: pt.confidence,
          status: pt.status,
          confirmedTransactionId: pt.confirmedTransactionId,
          isIncome: pt.isIncome,
        );
        // WHY: 构造器把 createdAt 置为当前时间，此处还原真实创建时间，
        // 保证待确认列表按时间排序时历史记录位置正确
        restored.createdAt = pt.createdAt;
        await DatabaseService.pendingTransactions.put(restored.id, restored);
        migrated++;
      }
      return migrated;
    } finally {
      await box.close();
    }
  }

  /// 迁移商户-分类学习映射
  static Future<int> _recoverMerchantMap(
      Directory legacyDir, Directory recoveryDir) async {
    final box = await _openLegacyBox<String>(legacyDir, recoveryDir,
        'merchant_category_map', 'legacy_merchant_category_map');
    if (box == null) return 0;
    try {
      var migrated = 0;
      for (final key in box.keys) {
        if (DatabaseService.merchantCategoryMap.containsKey(key)) continue;
        final value = box.get(key);
        if (value == null) continue;
        await DatabaseService.merchantCategoryMap.put(key, value);
        migrated++;
      }
      return migrated;
    } finally {
      await box.close();
    }
  }
}
