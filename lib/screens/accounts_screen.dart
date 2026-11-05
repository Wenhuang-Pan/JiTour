import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:decimal/decimal.dart';
import '../theme/app_theme.dart';
import '../models/account.dart';
import '../services/account_service.dart';
import '../services/database_service.dart';
import '../services/test_data_service.dart';
import '../utils/app_snack.dart';
import '../utils/icon_library.dart';
import 'export_screen.dart';
import 'backup_screen.dart';
import 'transfer_screen.dart';
import 'account_detail_screen.dart';

class AccountsScreen extends StatelessWidget {
  const AccountsScreen({super.key});

  /// 资产清单的分组展示顺序（负债组固定最后）
  static const List<AccountType> _orderedTypes = [
    AccountType.normal,
    AccountType.providentFund,
    AccountType.pension,
    AccountType.stock,
    AccountType.liability,
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('资产'),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.swap_horiz_rounded),
            tooltip: '账户转账',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const TransferScreen()),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.backup_rounded),
            tooltip: '数据备份',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const BackupScreen()),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.file_download_rounded),
            tooltip: '数据导出',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ExportScreen()),
              );
            },
          ),
        ],
      ),
      body: ValueListenableBuilder(
        valueListenable: DatabaseService.accounts.listenable(),
        builder: (context, Box<Account> box, _) {
          final grouped = AccountService.getActiveAccountsByType();
          final totalAssets = AccountService.getTotalAssets();
          final totalLiabilities = AccountService.getTotalLiabilities();
          final netAssets = AccountService.getNetAssets();
          final accountCount = AccountService.getActiveAccounts().length;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(AppTheme.spaceLarge),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildNetAssetCard(
                  context,
                  netAssets,
                  totalAssets,
                  totalLiabilities,
                  accountCount,
                ),
                const SizedBox(height: AppTheme.spaceXLarge),
                _buildSectionTitle(context, '资产清单', '按账户类型分组展示'),
                const SizedBox(height: AppTheme.spaceMedium),
                if (grouped.isEmpty)
                  _buildEmptyState(context)
                else
                  // WHY: 资产清单按「资产 → 负债」分组展示，负债组固定在最后，
                  // 符合先净资产后欠款的阅读习惯
                  ..._orderedTypes
                      .where((type) => (grouped[type] ?? []).isNotEmpty)
                      .expand((type) {
                    final accounts = grouped[type]!;
                    return [
                      _buildTypeHeader(context, type, accounts),
                      ...accounts.map((account) => Padding(
                            padding: const EdgeInsets.only(
                                bottom: AppTheme.spaceSmall),
                            child: _buildAccountCard(context, account),
                          )),
                      const SizedBox(height: AppTheme.spaceMedium),
                    ];
                  }),
                const SizedBox(height: AppTheme.spaceXLarge),
                _buildQuickActions(context),
                const SizedBox(height: AppTheme.spaceXLarge),
                // 测试数据工具仅在开发模式显示
                if (kDebugMode) ...[
                  _buildTestDataTools(context),
                  const SizedBox(height: AppTheme.spaceXXXLarge),
                ],
              ],
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showAddAccountDialog(context),
        backgroundColor: AppTheme.getPrimaryColor(context),
        child: const Icon(Icons.add_rounded, color: Colors.white),
      ),
    );
  }

  Widget _buildNetAssetCard(
    BuildContext context,
    Decimal netAssets,
    Decimal totalAssets,
    Decimal totalLiabilities,
    int accountCount,
  ) {
    return Container(
      padding: const EdgeInsets.all(AppTheme.spaceXLarge),
      decoration: BoxDecoration(
        gradient: AppTheme.getPrimaryGradient(context),
        borderRadius: BorderRadius.circular(AppTheme.radiusXLarge),
        boxShadow: AppTheme.glowShadow(AppTheme.getPrimaryColor(context)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(AppTheme.spaceSmall),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.20),
                  borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                ),
                child: const Icon(
                  Icons.account_balance_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
              const SizedBox(width: AppTheme.spaceMedium),
              const Text(
                '净资产',
                style: TextStyle(
                  fontSize: AppTheme.textBodyLarge,
                  fontWeight: FontWeight.w500,
                  color: Colors.white,
                  letterSpacing: -0.2,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTheme.spaceSmall,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: netAssets >= Decimal.zero
                      ? AppTheme.successColor.withValues(alpha: 0.25)
                      : AppTheme.errorColor.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(AppTheme.radiusFull),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      netAssets >= Decimal.zero
                          ? Icons.trending_up_rounded
                          : Icons.trending_down_rounded,
                      size: 12,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 2),
                    Text(
                      netAssets >= Decimal.zero ? '资产健康' : '负债状态',
                      style: const TextStyle(
                        fontSize: AppTheme.textLabelSmall,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppTheme.spaceLarge),
          Text(
            '¥${netAssets.toStringAsFixed(2)}',
            style: const TextStyle(
              fontSize: 44,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              letterSpacing: -1.2,
              height: 1.1,
            ),
          ),
          const SizedBox(height: AppTheme.spaceXSmall),
          Text(
            '共 $accountCount 个账户',
            style: TextStyle(
              fontSize: AppTheme.textBodySmall,
              color: Colors.white.withValues(alpha: 0.85),
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: AppTheme.spaceLarge),
          // WHY: 净资产 = 总资产 - 总负债，明细行帮助用户理解口径
          Row(
            children: [
              Expanded(
                child: _buildAssetSummaryItem(
                  '总资产',
                  '¥${totalAssets.toStringAsFixed(2)}',
                ),
              ),
              Container(
                width: 1,
                height: 32,
                color: Colors.white.withValues(alpha: 0.25),
              ),
              Expanded(
                child: _buildAssetSummaryItem(
                  '总负债',
                  '¥${totalLiabilities.toStringAsFixed(2)}',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 汇总卡片内的资产/负债小项
  ///
  /// @param label 名称（总资产/总负债）
  /// @param value 金额文本
  Widget _buildAssetSummaryItem(String label, String value) {
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: AppTheme.textLabelSmall,
            color: Colors.white.withValues(alpha: 0.75),
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            fontSize: AppTheme.textBodyLarge,
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }

  /// 资产清单分组标题（含组内合计金额）
  ///
  /// @param context 构建上下文
  /// @param type 账户类型
  /// @param accounts 组内账户列表
  Widget _buildTypeHeader(
      BuildContext context, AccountType type, List<Account> accounts) {
    // O(n)：组内账户数量极少（<20），直接求和
    final Decimal subtotal = accounts.fold(
        Decimal.zero, (sum, account) => sum + account.currentBalance);
    return Padding(
      padding: const EdgeInsets.only(
        top: AppTheme.spaceSmall,
        bottom: AppTheme.spaceSmall,
      ),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 14,
            decoration: BoxDecoration(
              color: AppTheme.getPrimaryColor(context),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: AppTheme.spaceSmall),
          Text(
            type.label,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
          ),
          const Spacer(),
          Text(
            '¥${subtotal.toStringAsFixed(2)}',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppTheme.neutral500,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(
      BuildContext context, String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
        ),
        const SizedBox(height: AppTheme.spaceXSmall),
        Text(
          subtitle,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppTheme.neutral500,
              ),
        ),
      ],
    );
  }

  Widget _buildAccountCard(BuildContext context, Account account) {
    final icon = IconLibrary.getIconByName(account.iconName);
    final color = Color(account.colorValue);

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.getCardColor(context),
        borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
        boxShadow: AppTheme.cardShadow,
      ),
      child: InkWell(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => AccountDetailScreen(account: account),
            ),
          );
        },
        onLongPress: () => _showAccountOptionsDialog(context, account),
        borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.spaceMedium),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
                ),
                child: Icon(
                  icon,
                  color: color,
                  size: 26,
                ),
              ),
              const SizedBox(width: AppTheme.spaceMedium),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      account.name,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${account.type.label} · 初始: ¥${account.initialBalance.toStringAsFixed(2)}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppTheme.neutral500,
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppTheme.spaceSmall),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '¥${account.currentBalance.toStringAsFixed(2)}',
                    style: TextStyle(
                      fontSize: AppTheme.textTitleLarge,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.4,
                      // WHY: 负债账户正余额代表欠款，用红色直观警示；
                      // 非负债账户保持原有的正负配色逻辑
                      color: account.isLiability
                          ? (account.currentBalance > Decimal.zero
                              ? AppTheme.errorColor
                              : AppTheme.successColor)
                          : (account.currentBalance >= Decimal.zero
                              ? AppTheme.successColor
                              : AppTheme.errorColor),
                    ),
                  ),
                  const SizedBox(height: AppTheme.spaceXSmall),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTheme.spaceSmall,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: (account.isLiability
                              ? (account.currentBalance > Decimal.zero
                                  ? AppTheme.errorColor
                                  : AppTheme.successColor)
                              : (account.currentBalance >= Decimal.zero
                                  ? AppTheme.successColor
                                  : AppTheme.errorColor))
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(AppTheme.radiusFull),
                    ),
                    child: Text(
                      account.isLiability
                          ? (account.currentBalance > Decimal.zero
                              ? '欠款'
                              : '已还清')
                          : (account.currentBalance >= Decimal.zero
                              ? '正常'
                              : '透支'),
                      style: TextStyle(
                        fontSize: AppTheme.textLabelSmall,
                        fontWeight: FontWeight.w600,
                        color: account.isLiability
                            ? (account.currentBalance > Decimal.zero
                                ? AppTheme.errorColor
                                : AppTheme.successColor)
                            : (account.currentBalance >= Decimal.zero
                                ? AppTheme.successColor
                                : AppTheme.errorColor),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppTheme.spaceXLarge),
      decoration: BoxDecoration(
        color: AppTheme.neutral50,
        borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
        border: Border.all(
          color: AppTheme.neutral200,
          width: 1,
        ),
      ),
      child: Column(
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: AppTheme.neutral100,
              borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
            ),
            child: const Icon(
              Icons.wallet_rounded,
              size: 40,
              color: AppTheme.neutral400,
            ),
          ),
          const SizedBox(height: AppTheme.spaceLarge),
          Text(
            '暂无账户',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: AppTheme.neutral600,
                  fontWeight: FontWeight.w600,
                ),
          ),
          const SizedBox(height: AppTheme.spaceSmall),
          Text(
            '点击右下角按钮添加账户',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppTheme.neutral500,
                ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActions(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.neutral50,
        borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
        border: Border.all(
          color: AppTheme.neutral200,
          width: 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.spaceMedium),
        child: Row(
          children: [
            Expanded(
              child: _buildQuickActionButton(
                context,
                icon: Icons.swap_horiz_rounded,
                label: '转账',
                color: AppTheme.getPrimaryColor(context),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const TransferScreen()),
                  );
                },
              ),
            ),
            const SizedBox(width: AppTheme.spaceMedium),
            Expanded(
              child: _buildQuickActionButton(
                context,
                icon: Icons.edit_rounded,
                label: '调整余额',
                color: AppTheme.warningColor,
                onTap: () => _showAdjustBalanceDialog(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickActionButton(
    BuildContext context, {
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppTheme.spaceMedium,
          vertical: AppTheme.spaceSmall,
        ),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: AppTheme.spaceSmall),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTestDataTools(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.warningColor.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
        border: Border.all(
          color: AppTheme.warningColor.withValues(alpha: 0.2),
          width: 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.spaceLarge),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppTheme.warningColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                  ),
                  child: const Icon(
                    Icons.science_rounded,
                    color: AppTheme.warningColor,
                    size: 20,
                  ),
                ),
                const SizedBox(width: AppTheme.spaceMedium),
                Text(
                  '测试数据工具',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppTheme.warningColor,
                      ),
                ),
              ],
            ),
            const SizedBox(height: AppTheme.spaceSmall),
            Text(
              '生成模拟数据用于测试应用功能',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppTheme.neutral600,
                  ),
            ),
            const SizedBox(height: AppTheme.spaceMedium),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _generateTestData(context),
                    icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
                    label: const Text('生成测试数据'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.warningColor,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTheme.spaceMedium,
                        vertical: AppTheme.spaceSmall,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.circular(AppTheme.radiusMedium),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppTheme.spaceMedium),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _clearAllData(context),
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: const Text('清除所有数据'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.errorColor,
                      side: BorderSide(
                        color: AppTheme.errorColor.withValues(alpha: 0.5),
                        width: 1,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTheme.spaceMedium,
                        vertical: AppTheme.spaceSmall,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.circular(AppTheme.radiusMedium),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showAddAccountDialog(BuildContext context) async {
    final result = await showDialog<Account>(
      context: context,
      builder: (context) => const _AccountFormDialog(),
    );

    if (result != null) {
      await AccountService.createAccount(
        name: result.name,
        iconName: result.iconName,
        colorValue: result.colorValue,
        initialBalance: result.initialBalance,
        type: result.type,
      );

      if (context.mounted) {
        AppSnack.success(context, '账户 "${result.name}" 创建成功');
      }
    }
  }

  Future<void> _showAccountOptionsDialog(
      BuildContext context, Account account) async {
    await showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppTheme.radiusXLarge),
        ),
      ),
      builder: (context) => Container(
        padding: const EdgeInsets.all(AppTheme.spaceLarge),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppTheme.neutral300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: AppTheme.spaceLarge),
            Text(
              account.name,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: AppTheme.spaceMedium),
            ListTile(
              leading: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color:
                      AppTheme.getPrimaryColor(context).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                ),
                child: Icon(
                  Icons.edit_rounded,
                  color: AppTheme.getPrimaryColor(context),
                ),
              ),
              title: const Text('编辑账户'),
              subtitle: const Text('修改账户名称、图标、颜色'),
              onTap: () {
                Navigator.pop(context);
                _showEditAccountDialog(context, account);
              },
            ),
            ListTile(
              leading: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppTheme.warningColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                ),
                child: const Icon(
                  Icons.account_balance_wallet_rounded,
                  color: AppTheme.warningColor,
                ),
              ),
              title: const Text('调整余额'),
              subtitle: const Text('手动调整账户余额'),
              onTap: () {
                Navigator.pop(context);
                _showAdjustAccountBalanceDialog(context, account);
              },
            ),
            ListTile(
              leading: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppTheme.errorColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                ),
                child: const Icon(
                  Icons.delete_outline_rounded,
                  color: AppTheme.errorColor,
                ),
              ),
              title: const Text(
                '删除账户',
                style: TextStyle(color: AppTheme.errorColor),
              ),
              subtitle: const Text('账户将被隐藏，但数据保留'),
              onTap: () {
                Navigator.pop(context);
                _confirmDeleteAccount(context, account);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showEditAccountDialog(
      BuildContext context, Account account) async {
    final result = await showDialog<Account>(
      context: context,
      builder: (context) => _AccountFormDialog(account: account),
    );

    if (result != null) {
      account.name = result.name;
      account.iconName = result.iconName;
      account.colorValue = result.colorValue;
      account.typeIndex = result.typeIndex;
      await AccountService.updateAccount(account);

      if (context.mounted) {
        AppSnack.success(context, '账户 "${result.name}" 更新成功');
      }
    }
  }

  Future<void> _showAdjustAccountBalanceDialog(
      BuildContext context, Account account) async {
    final controller = TextEditingController(
      text: account.currentBalance.toStringAsFixed(2),
    );

    final result = await showDialog<Decimal>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
        ),
        title: Text('调整 ${account.name} 余额'),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: '当前余额',
            prefixText: '¥ ',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          ElevatedButton(
            onPressed: () {
              final newBalance = Decimal.tryParse(controller.text);
              Navigator.pop(context, newBalance);
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );

    if (result != null) {
      account.currentBalance = result;
      await AccountService.updateAccount(account);

      if (context.mounted) {
        AppSnack.success(context, '余额已更新');
      }
    }
  }

  Future<void> _confirmDeleteAccount(
      BuildContext context, Account account) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
        ),
        title: const Text('确认删除'),
        content: Text(
          '确定要删除账户 "${account.name}" 吗？\n\n'
          '账户将被隐藏，交易记录将保留。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.errorColor,
              foregroundColor: Colors.white,
            ),
            child: const Text('删除'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await AccountService.deleteAccount(account.id);

      if (context.mounted) {
        AppSnack.info(context, '账户 "${account.name}" 已删除');
      }
    }
  }

  Future<void> _showAdjustBalanceDialog(BuildContext context) async {
    final accounts = AccountService.getActiveAccounts();
    if (accounts.isEmpty) {
      AppSnack.error(context, '请先添加账户');
      return;
    }

    Account? selectedAccount = accounts.first;
    final controller = TextEditingController();

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
          ),
          title: const Text('调整账户余额'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<Account>(
                initialValue: selectedAccount,
                decoration: const InputDecoration(
                  labelText: '选择账户',
                ),
                items: accounts.map((account) {
                  return DropdownMenuItem(
                    value: account,
                    child: Text(account.name),
                  );
                }).toList(),
                onChanged: (value) {
                  setState(() {
                    selectedAccount = value;
                    controller.text =
                        value?.currentBalance.toStringAsFixed(2) ?? '';
                  });
                },
              ),
              const SizedBox(height: AppTheme.spaceMedium),
              TextField(
                controller: controller,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: '新余额',
                  prefixText: '¥ ',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(context, {
                  'account': selectedAccount,
                  'balance': Decimal.tryParse(controller.text) ??
                      selectedAccount!.currentBalance,
                });
              },
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );

    if (result != null) {
      final account = result['account'] as Account;
      final balance = result['balance'] as Decimal;

      account.currentBalance = balance;
      await AccountService.updateAccount(account);

      if (context.mounted) {
        AppSnack.success(
            context, '${account.name} 余额已更新为 ¥${balance.toStringAsFixed(2)}');
      }
    }
  }

  Future<void> _generateTestData(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
        ),
        title: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: AppTheme.warningColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
              ),
              child: const Icon(
                Icons.auto_fix_high_rounded,
                color: AppTheme.warningColor,
                size: 18,
              ),
            ),
            const SizedBox(width: AppTheme.spaceMedium),
            const Text('生成测试数据'),
          ],
        ),
        content: const Text(
          '这将生成最近3个月的模拟交易数据（约50-90笔）和预算数据。\n\n'
          '现有数据将被清除，确定要继续吗？',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text(
              '取消',
              style: TextStyle(color: AppTheme.neutral600),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.warningColor,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
              ),
            ),
            child: const Text('确定'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await TestDataService.generateTestData();
        if (context.mounted) {
          AppSnack.success(context, '测试数据生成成功！');
        }
      } catch (e) {
        if (context.mounted) {
          AppSnack.error(context, '生成失败: $e');
        }
      }
    }
  }

  Future<void> _clearAllData(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
        ),
        title: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: AppTheme.errorColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
              ),
              child: const Icon(
                Icons.delete_outline_rounded,
                color: AppTheme.errorColor,
                size: 18,
              ),
            ),
            const SizedBox(width: AppTheme.spaceMedium),
            const Text('清除所有数据'),
          ],
        ),
        content: const Text(
          '此操作将永久删除所有交易记录、预算数据和账户数据，无法恢复！\n\n'
          '建议先备份数据。确定要继续吗？',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text(
              '取消',
              style: TextStyle(color: AppTheme.neutral600),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.errorColor,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
              ),
            ),
            child: const Text('确定删除'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await DatabaseService.transactions.clear();
        await DatabaseService.budgets.clear();
        await DatabaseService.accounts.clear();

        // 重新创建默认账户
        await AccountService.init();

        if (context.mounted) {
          AppSnack.info(context, '所有数据已清除');
        }
      } catch (e) {
        if (context.mounted) {
          AppSnack.error(context, '清除失败: $e');
        }
      }
    }
  }
}

class _AccountFormDialog extends StatefulWidget {
  final Account? account;

  const _AccountFormDialog({this.account});

  @override
  State<_AccountFormDialog> createState() => _AccountFormDialogState();
}

class _AccountFormDialogState extends State<_AccountFormDialog> {
  final _nameController = TextEditingController();
  final _balanceController = TextEditingController();
  String _selectedIconName = '现金';
  int _selectedColorValue = 0xFFFFB020;
  AccountType _selectedType = AccountType.normal;

  /// 各账户类型可选的图标名
  ///
  /// WHY: 图标通过 [IconLibrary.getIconByName] 解析，名称必须与
  /// IconLibrary 中注册的一致，否则回退默认图标
  static const Map<AccountType, List<String>> _typeIconNames = {
    AccountType.normal: ['现金', '银行卡', '支付宝', '微信', '储蓄', '零钱'],
    AccountType.liability: ['房贷', '车贷', '借款', '信用卡', '负债'],
    AccountType.providentFund: ['公积金', '储蓄'],
    AccountType.pension: ['养老金', '储蓄'],
    AccountType.stock: ['股票', '投资', '理财'],
  };

  /// 各类型图标的默认颜色
  static const Map<String, int> _iconColors = {
    '现金': 0xFFFFB020,
    '银行卡': 0xFF2979FF,
    '支付宝': 0xFF00C853,
    '微信': 0xFF07C160,
    '储蓄': 0xFF651FFF,
    '零钱': 0xFFFFB020,
    '房贷': 0xFFEF4444,
    '车贷': 0xFFF97316,
    '借款': 0xFFEF4444,
    '信用卡': 0xFFFF5252,
    '负债': 0xFFEF4444,
    '公积金': 0xFF6366F1,
    '养老金': 0xFF0EA5E9,
    '股票': 0xFF10B981,
    '投资': 0xFF10B981,
    '理财': 0xFF8B5CF6,
  };

  @override
  void initState() {
    super.initState();
    if (widget.account != null) {
      _nameController.text = widget.account!.name;
      _balanceController.text =
          widget.account!.currentBalance.toStringAsFixed(2);
      _selectedIconName = widget.account!.iconName;
      _selectedColorValue = widget.account!.colorValue;
      _selectedType = widget.account!.type;
    } else {
      _balanceController.text = '0.00';
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _balanceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppTheme.spaceLarge),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.account != null ? '编辑账户' : '添加账户',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: AppTheme.spaceLarge),

            // 账户名称
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: '账户名称',
                hintText: '例如：我的银行卡',
              ),
            ),
            const SizedBox(height: AppTheme.spaceMedium),

            // 账户类型
            Text(
              '账户类型',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: AppTheme.spaceSmall),
            Wrap(
              spacing: AppTheme.spaceSmall,
              runSpacing: AppTheme.spaceSmall,
              children: AccountsScreen._orderedTypes.map((type) {
                final isSelected = type == _selectedType;
                final primaryColor = AppTheme.getPrimaryColor(context);
                return ChoiceChip(
                  label: Text(type.label),
                  selected: isSelected,
                  onSelected: (selected) {
                    if (!selected) return;
                    setState(() {
                      _selectedType = type;
                      // WHY: 切换类型后图标池随之变化，若当前图标不在新池
                      // 内则回退到该池第一个，保证 getIconByName 可解析
                      final pool = _typeIconNames[type]!;
                      if (!pool.contains(_selectedIconName)) {
                        _selectedIconName = pool.first;
                      }
                      _selectedColorValue =
                          _iconColors[_selectedIconName] ?? 0xFF9E9E9E;
                    });
                  },
                  selectedColor: primaryColor.withValues(alpha: 0.15),
                  labelStyle: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: isSelected ? primaryColor : AppTheme.neutral600,
                  ),
                  side: BorderSide(
                    color: isSelected ? primaryColor : AppTheme.neutral200,
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: AppTheme.spaceMedium),

            // 初始余额（负债账户填写欠款总额）
            TextField(
              controller: _balanceController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: _selectedType == AccountType.liability
                    ? '欠款总额'
                    : '初始余额',
                prefixText: '¥ ',
              ),
            ),
            const SizedBox(height: AppTheme.spaceLarge),

            // 图标选择
            Text(
              '选择图标',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: AppTheme.spaceSmall),
            Wrap(
              spacing: AppTheme.spaceSmall,
              runSpacing: AppTheme.spaceSmall,
              children: _typeIconNames[_selectedType]!.map((name) {
                final isSelected = name == _selectedIconName;
                return InkWell(
                  onTap: () {
                    setState(() {
                      _selectedIconName = name;
                      _selectedColorValue = _iconColors[name] ?? 0xFF9E9E9E;
                    });
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.all(AppTheme.spaceSmall),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? Color(_selectedColorValue).withValues(alpha: 0.2)
                          : AppTheme.neutral100,
                      borderRadius:
                          BorderRadius.circular(AppTheme.radiusMedium),
                      border: Border.all(
                        color: isSelected
                            ? Color(_selectedColorValue)
                            : AppTheme.neutral200,
                        width: isSelected ? 2 : 1,
                      ),
                    ),
                    child: Icon(
                      IconLibrary.getIconByName(name),
                      color: isSelected
                          ? Color(_selectedColorValue)
                          : AppTheme.neutral600,
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: AppTheme.spaceLarge),

            // 操作按钮
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('取消'),
                ),
                const SizedBox(width: AppTheme.spaceSmall),
                ElevatedButton(
                  onPressed: _saveAccount,
                  child: Text(widget.account != null ? '保存' : '添加'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _saveAccount() {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      AppSnack.error(context, '请输入账户名称');
      return;
    }

    // 检查名称是否重复
    final existingAccount = AccountService.getAccountByName(name);
    if (existingAccount != null &&
        (widget.account == null || existingAccount.id != widget.account!.id)) {
      AppSnack.error(context, '账户名称已存在');
      return;
    }

    final balance = Decimal.tryParse(_balanceController.text) ?? Decimal.zero;

    final account = Account(
      id: widget.account?.id ?? '',
      name: name,
      iconName: _selectedIconName,
      colorValue: _selectedColorValue,
      initialBalance: widget.account?.initialBalance ?? balance,
      currentBalance: widget.account?.currentBalance ?? balance,
      sortOrder: widget.account?.sortOrder ?? 0,
      typeIndex: _selectedType.index,
    );

    Navigator.pop(context, account);
  }
}
