import 'package:decimal/decimal.dart';
import 'package:hive/hive.dart';

/// 金额精度工具：十进制精确运算与 Hive 序列化
///
/// WHY: double 存在二进制浮点误差（0.1+0.2≠0.3），金融场景必须用 Decimal。
/// Hive 默认不支持 Decimal，通过本文件的 [DecimalAdapter] 序列化为 String 存储。

/// 将动态值安全转换为 Decimal，兼容旧数据中存储的 double/int
///
/// WHY: 历史 Hive 数据金额以 double 存储，升级后读取时需无损转换。
/// 用 `raw.toString()` 而非 `Decimal.fromDouble(raw)`，因为 fromDouble 可能
/// 引入额外二进制浮点展开（如 0.1 → 0.10000000000000000555...），
/// toString() 得到的是 Dart 已舍入的十进制表示，更符合用户感知。
///
/// @param raw 可能是 double、int、String、Decimal 或 null
/// @return 转换后的 Decimal；无法识别时返回 Decimal.zero
Decimal parseDecimal(dynamic raw) {
  if (raw == null) return Decimal.zero;
  if (raw is Decimal) return raw;
  if (raw is int) return Decimal.fromInt(raw);
  if (raw is double) {
    // WHY: double.toString() 会输出最短十进制表示（如 0.1 而非 0.10000...02），
    // 再 Decimal.parse 可得到与用户输入一致的精确值
    return Decimal.parse(raw.toString());
  }
  if (raw is String) {
    if (raw.isEmpty) return Decimal.zero;
    return Decimal.tryParse(raw) ?? Decimal.zero;
  }
  return Decimal.zero;
}

/// 金额格式化：统一两位小数输出
///
/// @param value 金额
/// @return 如 "100.00"、"10.50"
String formatMoney(Decimal value) {
  return value.toStringAsFixed(2);
}

/// 求值金额加减表达式
///
/// WHY: 记账键盘支持 "50+30-20" 这类连续加减，求值必须走 Decimal 保证精度；
/// 抽离为纯函数便于单测，也避免表达式逻辑散落在页面私有方法中。
/// 按 +/- 前瞻分割后，每个 token 自带符号（如 "-25.5"），统一累加即可；
/// 若再按 `startsWith('-')` 执行减法，负号会被算两次导致减法越算越大
/// （v3.4.3 用户反馈「自带键盘减法错误」）。
///
/// @param expression 形如 "100-25.5+10" 的金额表达式
/// @return 整数结果不带小数位（如 "80"），小数结果保留两位（如 "74.50"）；
///         解析失败时返回原表达式
String evaluateAmountExpression(String expression) {
  try {
    final List<String> tokens = expression.split(RegExp(r'(?=[+-])'));
    Decimal result = Decimal.zero;
    bool first = true;
    for (final String token in tokens) {
      // 空串与孤立运算符（如用户刚按下 "100-" 时的尾部减号）直接跳过
      if (token.isEmpty || token == '+' || token == '-') continue;
      final Decimal? value = Decimal.tryParse(token);
      // 解析失败说明用户输入了非法片段，原样返回避免展示错误金额
      if (value == null) return expression;
      result = first ? value : result + value;
      first = false;
    }
    // 全是运算符时无法求值，原样返回
    if (first) return expression;
    // WHY: 整数时不显示小数点，提升可读性
    return result == result.round()
        ? result.round().toString()
        : result.toStringAsFixed(2);
  } catch (_) {
    return expression;
  }
}

/// Hive 类型适配器：Decimal ↔ String
///
/// WHY: Hive 默认不识别 Decimal，注册后 writer.write(decimal) 会自动调用此适配器。
/// 新数据存 String（如 "10.50"），旧数据（double）由模型的 parseDecimal 兼容读取。
class DecimalAdapter extends TypeAdapter<Decimal> {
  @override
  final int typeId = 100;

  @override
  Decimal read(BinaryReader reader) {
    final raw = reader.read();
    return parseDecimal(raw);
  }

  @override
  void write(BinaryWriter writer, Decimal obj) {
    writer.write(obj.toString());
  }
}
