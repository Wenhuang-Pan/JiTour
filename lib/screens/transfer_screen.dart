import 'package:flutter/material.dart';
import 'package:decimal/decimal.dart';
import '../theme/app_theme.dart';
import '../utils/app_snack.dart';
import '../models/account.dart';
import '../models/transaction.dart';
import '../services/account_service.dart';
import '../services/database_service.dart';
import '../utils/icon_library.dart';

class TransferScreen extends StatefulWidget {
  /// 编辑模式时传入的待编辑转账交易，新增模式为 null
  final Transaction? editingTransaction;

  /// 新增模式下的默认转入账户名（从账户详情页进入时带入当前账户）
  final String? initialToAccountName;

  const TransferScreen({
    super.key,
    this.editingTransaction,
    this.initialToAccountName,
  });

  @override
  State<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends State<TransferScreen> {
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();
  Account? _fromAccount;
  Account? _toAccount;
  bool _isLoading = false;

  /// 是否处于编辑模式
  bool get _isEditing => widget.editingTransaction != null;

  @override
  void initState() {
    super.initState();
    final tx = widget.editingTransaction;
    if (tx != null) {
      // WHY: 编辑模式回填原转账的金额/备注与转出、转入账户；
      // 仅匹配活跃账户，防止已停用账户不在下拉项中触发断言
      _amountController.text = tx.amount.toStringAsFixed(2);
      _noteController.text = tx.note ?? '';
      final active = AccountService.getActiveAccounts();
      _fromAccount = active.where((a) => a.name == tx.account).firstOrNull;
      final toName = tx.account2;
      _toAccount = (toName == null || toName.isEmpty)
          ? null
          : active.where((a) => a.name == toName).firstOrNull;
    } else if (widget.initialToAccountName != null) {
      // WHY: 从资产详情页发起转账时默认选中当前账户为转入账户（用户要求），
      // 转出账户由用户自行选择，仍可互相切换
      final active = AccountService.getActiveAccounts();
      _toAccount = active
          .where((a) => a.name == widget.initialToAccountName)
          .firstOrNull;
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  /// 当前转出账户的可用余额
  ///
  /// WHY: 编辑原转账时，转出账户余额里已扣过原转账金额，
  /// 计算可用余额需把原金额加回，避免改大金额被误判余额不足
  Decimal _availableFromBalance() {
    final from = _fromAccount;
    if (from == null) return Decimal.zero;
    final editing = widget.editingTransaction;
    if (editing != null && from.name == editing.account) {
      return from.currentBalance + editing.amount;
    }
    return from.currentBalance;
  }

  @override
  Widget build(BuildContext context) {
    final accounts = AccountService.getActiveAccounts();

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? '编辑转账' : '账户转账'),
        elevation: 0,
        actions: [
          if (_isEditing)
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded),
              color: AppTheme.errorColor,
              tooltip: '删除转账',
              onPressed: _deleteTransfer,
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppTheme.spaceLarge),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 转账说明卡片
            Container(
              padding: const EdgeInsets.all(AppTheme.spaceMedium),
              decoration: BoxDecoration(
                color: AppTheme.primaryColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    color: AppTheme.primaryColor,
                    size: 20,
                  ),
                  SizedBox(width: AppTheme.spaceSmall),
                  Expanded(
                    child: Text(
                      '转账会在账户间移动资金，不会影响总资产',
                      style: TextStyle(
                        color: AppTheme.primaryColor,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppTheme.spaceXLarge),

            // 转账示意图
            _buildTransferDiagram(),
            const SizedBox(height: AppTheme.spaceXLarge),

            // 转出账户
            Text(
              '转出账户',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: AppTheme.spaceSmall),
            _buildAccountSelector(
              accounts: accounts,
              selectedAccount: _fromAccount,
              onChanged: (account) {
                setState(() {
                  _fromAccount = account;
                });
              },
              excludeAccount: _toAccount,
              hint: '请选择转出账户',
            ),
            const SizedBox(height: AppTheme.spaceXLarge),

            // 转入账户
            Text(
              '转入账户',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: AppTheme.spaceSmall),
            _buildAccountSelector(
              accounts: accounts,
              selectedAccount: _toAccount,
              onChanged: (account) {
                setState(() {
                  _toAccount = account;
                });
              },
              excludeAccount: _fromAccount,
              hint: '请选择转入账户',
            ),
            const SizedBox(height: AppTheme.spaceXLarge),

            // 转账金额
            Text(
              '转账金额',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: AppTheme.spaceSmall),
            TextField(
              controller: _amountController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w700,
              ),
              decoration: InputDecoration(
                prefixText: '¥ ',
                // WHY: ¥ 前缀与输入框填充改用主题自适应颜色，
                // 避免暗色模式下深色文字/白色输入框与背景不协调
                prefixStyle: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
                hintText: '0.00',
                hintStyle: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.neutral300,
                ),
                filled: true,
                fillColor: AppTheme.getSecondaryBackground(context),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
                  borderSide: const BorderSide(
                    color: AppTheme.primaryColor,
                    width: 2,
                  ),
                ),
              ),
              onChanged: (_) => setState(() {}),
            ),
            if (_fromAccount != null) ...[
              const SizedBox(height: AppTheme.spaceXSmall),
              Text(
                '可用余额: ¥${_availableFromBalance().toStringAsFixed(2)}',
                style: const TextStyle(
                  color: AppTheme.neutral500,
                  fontSize: 12,
                ),
              ),
            ],
            const SizedBox(height: AppTheme.spaceXLarge),

            // 备注
            Text(
              '备注（可选）',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: AppTheme.spaceSmall),
            TextField(
              controller: _noteController,
              maxLines: 2,
              decoration: InputDecoration(
                hintText: '添加备注...',
                hintStyle: const TextStyle(color: AppTheme.neutral400),
                filled: true,
                fillColor: AppTheme.neutral50,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
                  borderSide: const BorderSide(
                    color: AppTheme.primaryColor,
                    width: 2,
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppTheme.spaceXXLarge),

            // 转账按钮
            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton(
                onPressed: _canTransfer() ? _performTransfer : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryColor,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: AppTheme.neutral300,
                  disabledForegroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
                  ),
                  elevation: 0,
                ),
                child: _isLoading
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : Text(
                        _isEditing ? '保存修改' : '确认转账',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTransferDiagram() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _buildAccountPreview(
          account: _fromAccount,
          label: '转出',
        ),
        const SizedBox(width: AppTheme.spaceMedium),
        Container(
          padding: const EdgeInsets.all(AppTheme.spaceSmall),
          decoration: BoxDecoration(
            color: AppTheme.primaryColor.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
          ),
          child: const Icon(
            Icons.arrow_forward_rounded,
            color: AppTheme.primaryColor,
            size: 20,
          ),
        ),
        const SizedBox(width: AppTheme.spaceMedium),
        _buildAccountPreview(
          account: _toAccount,
          label: '转入',
        ),
      ],
    );
  }

  Widget _buildAccountPreview({
    Account? account,
    required String label,
  }) {
    return Column(
      children: [
        Container(
          width: 60,
          height: 60,
          decoration: BoxDecoration(
            color: account != null
                ? Color(account.colorValue).withValues(alpha: 0.1)
                : AppTheme.neutral100,
            borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
            border: Border.all(
              color: account != null
                  ? Color(account.colorValue)
                  : AppTheme.neutral300,
              width: 2,
            ),
          ),
          child: Icon(
            account != null
                ? IconLibrary.getIconByName(account.iconName)
                : Icons.account_balance_wallet_outlined,
            color: account != null
                ? Color(account.colorValue)
                : AppTheme.neutral400,
            size: 28,
          ),
        ),
        const SizedBox(height: AppTheme.spaceXSmall),
        Text(
          account?.name ?? label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: account != null ? AppTheme.neutral800 : AppTheme.neutral400,
          ),
        ),
      ],
    );
  }

  Widget _buildAccountSelector({
    required List<Account> accounts,
    required Account? selectedAccount,
    required Function(Account?) onChanged,
    Account? excludeAccount,
    required String hint,
  }) {
    final availableAccounts =
        accounts.where((a) => a.id != excludeAccount?.id).toList();

    if (availableAccounts.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(AppTheme.spaceMedium),
        decoration: BoxDecoration(
          color: AppTheme.neutral50,
          borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
          border: Border.all(color: AppTheme.neutral200),
        ),
        child: const Text(
          '请先添加至少两个账户',
          style: TextStyle(color: AppTheme.neutral500),
        ),
      );
    }

    return DropdownButtonFormField<Account>(
      initialValue: selectedAccount,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: AppTheme.neutral400),
        filled: true,
        fillColor: AppTheme.neutral50,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
          borderSide: const BorderSide(
            color: AppTheme.primaryColor,
            width: 2,
          ),
        ),
      ),
      items: availableAccounts.map((account) {
        return DropdownMenuItem(
          value: account,
          // WHY: DropdownMenuItem 在菜单测量时宽度约束无界，Row 内不能用 Spacer/Expanded，
          // 否则抛 "RenderFlex children have non-zero flex but incoming width constraints are unbounded"
          // 导致转账页整页空白（Web/桌面端实测）
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: Color(account.colorValue).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                ),
                child: Icon(
                  IconLibrary.getIconByName(account.iconName),
                  color: Color(account.colorValue),
                  size: 18,
                ),
              ),
              const SizedBox(width: AppTheme.spaceSmall),
              Text(account.name),
              const SizedBox(width: AppTheme.spaceMedium),
              Text(
                '¥${account.currentBalance.toStringAsFixed(2)}',
                style: const TextStyle(
                  color: AppTheme.neutral500,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        );
      }).toList(),
      onChanged: onChanged,
    );
  }

  bool _canTransfer() {
    if (_fromAccount == null || _toAccount == null) return false;
    if (_fromAccount!.id == _toAccount!.id) return false;

    final amount = Decimal.tryParse(_amountController.text);
    if (amount == null || amount <= Decimal.zero) return false;

    if (amount > _availableFromBalance()) return false;

    return true;
  }

  Future<void> _performTransfer() async {
    setState(() {
      _isLoading = true;
    });

    try {
      final amount = Decimal.parse(_amountController.text);
      final note = _noteController.text.trim();
      final editing = widget.editingTransaction;

      if (editing != null) {
        await AccountService.updateTransfer(
          transaction: editing,
          fromAccountId: _fromAccount!.id,
          toAccountId: _toAccount!.id,
          amount: amount,
          note: note.isNotEmpty ? note : null,
        );
      } else {
        await AccountService.transfer(
          fromAccountId: _fromAccount!.id,
          toAccountId: _toAccount!.id,
          amount: amount,
          note: note.isNotEmpty ? note : null,
        );
      }

      if (mounted) {
        AppSnack.success(
          context,
          editing != null
              ? '转账已修改: ${_fromAccount!.name} → ${_toAccount!.name} ¥${amount.toStringAsFixed(2)}'
              : '转账成功: ${_fromAccount!.name} → ${_toAccount!.name} ¥${amount.toStringAsFixed(2)}',
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        AppSnack.error(context, '转账失败: $e');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  /// 删除当前转账记录（软删除进回收站，并支持撤销恢复）
  Future<void> _deleteTransfer() async {
    final tx = widget.editingTransaction;
    if (tx == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('确认删除'),
        content: const Text('确定要删除这笔转账吗？删除后将移入回收站，30 天内可恢复。'),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusXLarge),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(foregroundColor: AppTheme.errorColor),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    // WHY: 软删除会双向回滚两个账户余额（转出加回、转入扣回），
    // 撤销时 restoreTransaction 会再次双向应用，余额保持一致
    final deleted = await DatabaseService.softDeleteTransaction(tx.id);
    if (!mounted) return;
    navigator.pop();
    if (deleted) {
      AppSnack.showOn(
        messenger,
        '已移入回收站',
        type: AppSnackType.success,
        actionLabel: '撤销',
        onAction: () {
          DatabaseService.restoreTransaction(tx.id);
        },
        duration: const Duration(seconds: 3),
      );
    } else {
      AppSnack.showOn(
        messenger,
        '删除失败',
        type: AppSnackType.error,
        duration: const Duration(seconds: 3),
      );
    }
  }
}
