import 'package:hive/hive.dart';
import 'package:decimal/decimal.dart';
import '../utils/decimal_util.dart';

part 'account.g.dart';

/// 账户类型
///
/// WHY: 资产清单需要区分资金/负债/投资等口径；用 int 索引存储而非
/// Hive 枚举适配器，避免新增枚举适配器注册成本，老数据默认 normal 免迁移
enum AccountType {
  /// 资金账户（现金/银行卡/支付宝/微信等）
  normal,

  /// 负债账户（房贷/车贷/借款等，余额表示欠款金额）
  liability,

  /// 公积金
  providentFund,

  /// 养老金
  pension,

  /// 股票/投资
  stock,
}

/// 账户类型扩展
extension AccountTypeX on AccountType {
  /// 类型中文名
  String get label {
    switch (this) {
      case AccountType.normal:
        return '资金账户';
      case AccountType.liability:
        return '负债账户';
      case AccountType.providentFund:
        return '公积金';
      case AccountType.pension:
        return '养老金';
      case AccountType.stock:
        return '股票/投资';
    }
  }

  /// int 索引转枚举，越界回退 normal
  static AccountType fromIndex(int index) {
    if (index < 0 || index >= AccountType.values.length) {
      return AccountType.normal;
    }
    return AccountType.values[index];
  }
}

@HiveType(typeId: 3)
class Account extends HiveObject {
  @HiveField(0)
  String id;

  @HiveField(1)
  String name;

  @HiveField(2)
  String iconName;

  @HiveField(3)
  int colorValue;

  @HiveField(4)
  Decimal initialBalance;

  @HiveField(5)
  Decimal currentBalance;

  @HiveField(6)
  bool isActive;

  @HiveField(7)
  int sortOrder;

  @HiveField(8)
  DateTime createdAt;

  @HiveField(9)
  DateTime updatedAt;

  /// 账户类型索引，对应 [AccountType] 枚举下标
  ///
  /// WHY: 旧数据无此字段，defaultValue 0（normal）保证兼容免迁移
  @HiveField(10, defaultValue: 0)
  int typeIndex;

  Account({
    required this.id,
    required this.name,
    required this.iconName,
    required this.colorValue,
    Decimal? initialBalance,
    Decimal? currentBalance,
    this.isActive = true,
    this.sortOrder = 0,
    DateTime? createdAt,
    DateTime? updatedAt,
    this.typeIndex = 0,
  })  : initialBalance = initialBalance ?? Decimal.zero,
        currentBalance = currentBalance ?? Decimal.zero,
        createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  /// 账户类型枚举
  AccountType get type => AccountTypeX.fromIndex(typeIndex);

  /// 设置账户类型
  set type(AccountType value) => typeIndex = value.index;

  /// 是否为负债账户（余额表示欠款金额，净资产计算时需扣除）
  bool get isLiability => type == AccountType.liability;

  Account copyWith({
    String? id,
    String? name,
    String? iconName,
    int? colorValue,
    Decimal? initialBalance,
    Decimal? currentBalance,
    bool? isActive,
    int? sortOrder,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? typeIndex,
  }) {
    return Account(
      id: id ?? this.id,
      name: name ?? this.name,
      iconName: iconName ?? this.iconName,
      colorValue: colorValue ?? this.colorValue,
      initialBalance: initialBalance ?? this.initialBalance,
      currentBalance: currentBalance ?? this.currentBalance,
      isActive: isActive ?? this.isActive,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
      typeIndex: typeIndex ?? this.typeIndex,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'iconName': iconName,
      'colorValue': colorValue,
      'initialBalance': initialBalance.toString(),
      'currentBalance': currentBalance.toString(),
      'isActive': isActive,
      'sortOrder': sortOrder,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
      'typeIndex': typeIndex,
    };
  }

  factory Account.fromJson(Map<String, dynamic> json) {
    return Account(
      id: json['id'] as String,
      name: json['name'] as String,
      iconName: json['iconName'] as String,
      colorValue: json['colorValue'] as int,
      initialBalance: parseDecimal(json['initialBalance']),
      currentBalance: parseDecimal(json['currentBalance']),
      isActive: json['isActive'] as bool? ?? true,
      sortOrder: json['sortOrder'] as int? ?? 0,
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'] as String)
          : DateTime.now(),
      updatedAt: json['updatedAt'] != null
          ? DateTime.parse(json['updatedAt'] as String)
          : DateTime.now(),
      // WHY: 老版本备份无 typeIndex 字段，按资金账户处理
      typeIndex: json['typeIndex'] as int? ?? 0,
    );
  }
}
