import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:intl/intl.dart';

import '../services/ai_analysis_service.dart';
import '../theme/app_theme.dart';
import '../utils/app_snack.dart';
import '../widgets/markdown_view.dart';
import 'image_preview_screen.dart';

/// AI 账单分析页面
///
/// WHY: 提供预设分析模板，用户点击后调用 AiAnalysisService 获取
/// 智谱 GLM-4-Flash 的分析结果，以自然语言展示。
class AiAnalysisScreen extends StatefulWidget {
  /// 构造 AI 分析页
  const AiAnalysisScreen({super.key});

  @override
  State<AiAnalysisScreen> createState() => _AiAnalysisScreenState();
}

class _AiAnalysisScreenState extends State<AiAnalysisScreen> {
  /// 当前选中的分析模板
  AnalysisTemplate? _selectedTemplate;

  /// 分析结果文本
  String? _result;

  /// 是否正在加载
  bool _isLoading = false;

  /// 错误信息
  String? _error;

  /// 结果卡片截图边界（仅包裹品牌头部 + 分析正文，不含操作按钮）
  final GlobalKey _resultKey = GlobalKey();

  /// 是否正在导出图片（避免长文本编码期间重复点击）
  bool _isExporting = false;

  /// 当前选中的时间范围（默认本月）
  _TimeRangeOption _rangeOption = _TimeRangeOption.thisMonth;

  /// 自定义区间的起止日期（仅选择「自定义」时使用）
  DateTimeRange? _customRange;

  /// 预设分析模板列表
  static const List<_TemplateDef> _templates = [
    _TemplateDef(
      template: AnalysisTemplate.expenseStructure,
      title: '消费结构分析',
      desc: '分析各类支出占比，判断是否合理',
      icon: Icons.pie_chart_rounded,
    ),
    _TemplateDef(
      template: AnalysisTemplate.abnormalExpense,
      title: '异常支出提醒',
      desc: '检查单笔过大或占比异常的支出',
      icon: Icons.warning_amber_rounded,
    ),
    _TemplateDef(
      template: AnalysisTemplate.savingsAdvice,
      title: '储蓄优化建议',
      desc: '根据收支情况给出储蓄建议',
      icon: Icons.savings_rounded,
    ),
  ];

  /// 当前时间范围的展示文案（含具体日期）
  String get _rangeLabel {
    final (DateTime start, DateTime end) = _resolveRange();
    final String base = switch (_rangeOption) {
      _TimeRangeOption.thisMonth => '${start.year}年${start.month}月',
      _TimeRangeOption.lastMonth => '${start.year}年${start.month}月（上月）',
      _TimeRangeOption.last3Months => '近3个月',
      _TimeRangeOption.last6Months => '近6个月',
      _TimeRangeOption.thisYear => '${start.year}年全年',
      _TimeRangeOption.custom => '自定义',
    };
    return '$base（${DateFormat('yyyy/M/d').format(start)} ~ ${DateFormat('yyyy/M/d').format(end)}）';
  }

  /// 将当前选项解析为具体起止日期
  ///
  /// WHY: 结束时间统一截到当天 23:59:59，保证跨日的边界交易被纳入
  (DateTime, DateTime) _resolveRange() {
    final DateTime now = DateTime.now();
    final DateTime endOfDay = DateTime(now.year, now.month, now.day, 23, 59, 59);
    switch (_rangeOption) {
      case _TimeRangeOption.thisMonth:
        return (DateTime(now.year, now.month, 1), endOfDay);
      case _TimeRangeOption.lastMonth:
        final DateTime firstOfMonth = DateTime(now.year, now.month, 1);
        return (
          DateTime(now.year, now.month - 1, 1),
          firstOfMonth.subtract(const Duration(seconds: 1)),
        );
      case _TimeRangeOption.last3Months:
        return (DateTime(now.year, now.month - 2, 1), endOfDay);
      case _TimeRangeOption.last6Months:
        return (DateTime(now.year, now.month - 5, 1), endOfDay);
      case _TimeRangeOption.thisYear:
        return (DateTime(now.year, 1, 1), endOfDay);
      case _TimeRangeOption.custom:
        final DateTimeRange? range = _customRange;
        if (range != null) {
          return (
            range.start,
            DateTime(range.end.year, range.end.month, range.end.day, 23, 59, 59),
          );
        }
        return (DateTime(now.year, now.month, 1), endOfDay);
    }
  }

  /// 选择自定义日期区间
  Future<void> _pickCustomRange() async {
    final DateTime now = DateTime.now();
    final DateTimeRange? picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000, 1, 1),
      lastDate: now,
      initialDateRange: _customRange ??
          DateTimeRange(start: DateTime(now.year, now.month, 1), end: now),
    );
    if (picked != null && mounted) {
      setState(() {
        _rangeOption = _TimeRangeOption.custom;
        _customRange = picked;
        // WHY: 换区间后旧结果口径已失效，清空避免误读
        _result = null;
        _error = null;
      });
    }
  }

  /// 切换预设时间范围
  ///
  /// @param option 预设范围选项
  void _selectRange(_TimeRangeOption option) {
    if (option == _TimeRangeOption.custom) {
      _pickCustomRange();
      return;
    }
    setState(() {
      _rangeOption = option;
      _result = null;
      _error = null;
    });
  }

  /// 执行 AI 分析。
  ///
  /// @param template 选中的分析模板。
  Future<void> _runAnalysis(AnalysisTemplate template) async {
    setState(() {
      _selectedTemplate = template;
      _isLoading = true;
      _result = null;
      _error = null;
    });

    try {
      final (DateTime start, DateTime end) = _resolveRange();
      final text = await AiAnalysisService.analyze(
        template: template,
        startDate: start,
        endDate: end,
        periodLabel: _rangeLabel,
      );
      if (mounted) {
        setState(() {
          _result = text;
          _isLoading = false;
        });
      }
    } on AiAnalysisException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _isLoading = false;
        });
      }
    } catch (e) {
      // WHY: 兜底捕获未预期异常，禁止静默失败
      if (mounted) {
        setState(() {
          _error = '分析失败: ${e.toString()}';
          _isLoading = false;
        });
      }
    }
  }

  /// 当前分析模板的中文标题（导出图片时作为副标题）
  String get _resultTitle {
    for (final _TemplateDef def in _templates) {
      if (def.template == _selectedTemplate) return def.title;
    }
    return '账单分析';
  }

  /// 将分析结果卡片导出为 PNG 图片：生成后跳转预览页，由用户选择保存或分享
  ///
  /// WHY: 用 RepaintBoundary.toImage 直接重放已渲染的 Markdown 结果，
  /// 无需引入额外截图依赖；v3.5.0 起改为「先预览再决定」流程，
  /// 保存/分享交互统一收敛到 ImagePreviewScreen
  Future<void> _exportResultImage() async {
    if (_isExporting) return;
    final RenderRepaintBoundary? boundary =
        _resultKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) {
      _showSnack('暂无可导出的分析结果');
      return;
    }

    setState(() => _isExporting = true);
    try {
      // WHY: 与统计页导出策略一致，输出总像素限制约 1600 万，
      // 分析文本很长时自动降倍，避免一次性位图过大导致 OOM
      const double maxPixels = 16000000.0;
      final double area = boundary.size.width * boundary.size.height;
      double pixelRatio = 3.0;
      if (area * pixelRatio * pixelRatio > maxPixels) {
        pixelRatio = math.sqrt(maxPixels / area);
      }

      final ui.Image image = await boundary.toImage(pixelRatio: pixelRatio);
      final ByteData? byteData =
          await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (byteData == null) {
        throw StateError('图片编码失败');
      }
      final Uint8List bytes = byteData.buffer.asUint8List();

      final String fileName =
          'jitu_ai_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.png';

      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ImagePreviewScreen(
            imageBytes: bytes,
            fileName: fileName,
            shareSubject: '记途 AI 账单分析',
            saveDialogTitle: '保存分析结果图片',
          ),
        ),
      );
    } catch (e) {
      // WHY: 异常分支在 await 之后，使用 context 前须校验 mounted
      if (!mounted) return;
      _showSnack('导出失败: $e');
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  /// 统一展示导出结果提示
  ///
  /// @param message 提示文案
  /// @param isError 是否错误提示（红色背景，默认 true）
  void _showSnack(String message, {bool isError = true}) {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    AppSnack.showOn(
      messenger,
      message,
      type: isError ? AppSnackType.error : AppSnackType.success,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('AI 账单分析'),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppTheme.spaceMedium),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // WHY: 隐私提示，告知用户数据已脱敏
            Container(
              padding: const EdgeInsets.all(AppTheme.spaceMedium),
              decoration: BoxDecoration(
                color: AppTheme.getPrimaryColor(context).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.shield_rounded,
                    size: 20,
                    color: AppTheme.getPrimaryColor(context),
                  ),
                  const SizedBox(width: AppTheme.spaceSmall),
                  const Expanded(
                    child: Text(
                      '仅发送分类汇总数据，不包含商户名、账户名等敏感信息',
                      style: TextStyle(fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppTheme.spaceLarge),

            // 时间范围选择（默认本月；切换后需重新选择模板触发分析）
            _buildRangeSelector(context),
            const SizedBox(height: AppTheme.spaceMedium),

            // 模板卡片列表
            ..._templates.map((t) => _buildTemplateCard(context, t)),

            if (_isLoading) ...[
              const SizedBox(height: AppTheme.spaceLarge),
              _buildLoading(context),
            ],

            if (_error != null) ...[
              const SizedBox(height: AppTheme.spaceLarge),
              _buildError(context, _error!),
            ],

            if (_result != null) ...[
              const SizedBox(height: AppTheme.spaceLarge),
              _buildResult(context, _result!),
            ],
          ],
        ),
      ),
    );
  }

  /// 构建分析模板卡片。
  ///
  /// @param context 构建上下文。
  /// @param def 模板定义。
  /// @return 模板卡片 Widget。
  Widget _buildTemplateCard(BuildContext context, _TemplateDef def) {
    final isSelected = _selectedTemplate == def.template;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTheme.spaceSmall),
      child: Material(
        color: AppTheme.getCardColor(context),
        borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
          onTap: _isLoading ? null : () => _runAnalysis(def.template),
          child: Padding(
            padding: const EdgeInsets.all(AppTheme.spaceMedium),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(AppTheme.spaceSmall),
                  decoration: BoxDecoration(
                    color: AppTheme.getPrimaryColor(context)
                        .withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                  ),
                  child: Icon(
                    def.icon,
                    color: AppTheme.getPrimaryColor(context),
                  ),
                ),
                const SizedBox(width: AppTheme.spaceMedium),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        def.title,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        def.desc,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                if (isSelected)
                  Icon(
                    Icons.check_circle_rounded,
                    color: AppTheme.getPrimaryColor(context),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 构建加载状态。
  ///
  /// @param context 构建上下文。
  /// @return 加载 Widget。
  Widget _buildLoading(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppTheme.spaceLarge),
      decoration: BoxDecoration(
        color: AppTheme.getCardColor(context),
        borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
      ),
      child: Column(
        children: [
          CircularProgressIndicator(
            valueColor: AlwaysStoppedAnimation<Color>(
              AppTheme.getPrimaryColor(context),
            ),
          ),
          const SizedBox(height: AppTheme.spaceMedium),
          Text(
            'AI 正在分析您的账单...',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  /// 构建错误提示。
  ///
  /// @param context 构建上下文。
  /// @param message 错误信息。
  /// @return 错误 Widget。
  Widget _buildError(BuildContext context, String message) {
    return Container(
      padding: const EdgeInsets.all(AppTheme.spaceMedium),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
      ),
      child: Row(
        children: [
          Icon(
            Icons.error_outline_rounded,
            color: Theme.of(context).colorScheme.onErrorContainer,
          ),
          const SizedBox(width: AppTheme.spaceSmall),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onErrorContainer,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 构建时间范围选择器。
  ///
  /// WHY: AI 分析数据默认当月，用户可切换预设范围或自定义区间；
  /// 选择器为横向滚动 Chip，避免小屏溢出
  ///
  /// @param context 构建上下文。
  /// @return 时间范围选择器 Widget。
  Widget _buildRangeSelector(BuildContext context) {
    final Color primary = AppTheme.getPrimaryColor(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.date_range_rounded, size: 16, color: primary),
            const SizedBox(width: AppTheme.spaceXSmall),
            Text(
              '数据范围',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppTheme.spaceSmall),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: _TimeRangeOption.values.map((option) {
              final bool isSelected = option == _rangeOption;
              return Padding(
                padding: const EdgeInsets.only(right: AppTheme.spaceSmall),
                child: ChoiceChip(
                  label: Text(option.label),
                  selected: isSelected,
                  onSelected: _isLoading ? null : (_) => _selectRange(option),
                  selectedColor: primary.withValues(alpha: 0.15),
                  labelStyle: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: isSelected ? primary : AppTheme.neutral600,
                  ),
                  side: BorderSide(
                    color: isSelected ? primary : AppTheme.neutral200,
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: AppTheme.spaceXSmall),
        Text(
          _rangeLabel,
          style: const TextStyle(
            fontSize: 12,
            color: AppTheme.neutral500,
          ),
        ),
      ],
    );
  }

  /// 构建分析结果展示。
  ///
  /// WHY: 操作按钮放在 RepaintBoundary 之外，导出的图片只包含品牌头部
  /// 与分析正文，避免把「保存/分享」按钮一起截进图片
  ///
  /// @param context 构建上下文。
  /// @param result 分析结果文本。
  /// @return 结果展示 Widget。
  Widget _buildResult(BuildContext context, String result) {
    final Color primary = AppTheme.getPrimaryColor(context);
    final Color cardColor = AppTheme.getCardColor(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              Icons.auto_awesome_rounded,
              color: primary,
              size: 20,
            ),
            const SizedBox(width: AppTheme.spaceSmall),
            Text(
              '分析结果',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 15,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const Spacer(),
            IconButton(
              tooltip: '导出为图片（先预览）',
              onPressed: _isExporting ? null : _exportResultImage,
              icon: const Icon(Icons.image_rounded),
            ),
          ],
        ),
        const SizedBox(height: AppTheme.spaceSmall),
        // WHY: Container 使用不透明底色，避免 PNG 透明底在微信深色背景下发灰；
        // 只包裹头部与正文，padding 略大于页面卡片以适配图片阅读
        RepaintBoundary(
          key: _resultKey,
          child: Container(
            padding: const EdgeInsets.all(AppTheme.spaceLarge),
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: primary.withValues(alpha: 0.10),
                        borderRadius:
                            BorderRadius.circular(AppTheme.radiusSmall),
                      ),
                      child: Icon(
                        Icons.account_balance_wallet_rounded,
                        size: 18,
                        color: primary,
                      ),
                    ),
                    const SizedBox(width: AppTheme.spaceSmall),
                    Text(
                      '记途 · AI 账单分析',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                        color: primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppTheme.spaceMedium),
                Text(
                  _resultTitle,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 2),
                Text(
                  '数据范围 $_rangeLabel · 生成时间 ${DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now())}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.neutral500,
                  ),
                ),
                const SizedBox(height: AppTheme.spaceMedium),
                const Divider(height: 1, color: AppTheme.neutral300),
                const SizedBox(height: AppTheme.spaceMedium),
                // WHY: AI 返回的是 Markdown 文本，需渲染后再展示，
                // 否则用户会看到 `##`、`**` 等原始标记符号（v3.4.2 用户反馈）
                MarkdownView(
                  data: result,
                  baseStyle: TextStyle(
                    fontSize: 14,
                    height: 1.6,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// AI 分析数据的时间范围选项
enum _TimeRangeOption {
  /// 本月（默认）
  thisMonth('本月'),

  /// 上月
  lastMonth('上月'),

  /// 近3个月
  last3Months('近3个月'),

  /// 近6个月
  last6Months('近6个月'),

  /// 本年（快捷键）
  thisYear('本年'),

  /// 自定义区间
  custom('自定义');

  /// 选项展示文案
  final String label;

  const _TimeRangeOption(this.label);
}

/// 分析模板定义
class _TemplateDef {
  /// 模板类型
  final AnalysisTemplate template;

  /// 模板标题
  final String title;

  /// 模板描述
  final String desc;

  /// 模板图标
  final IconData icon;

  /// 构造模板定义
  ///
  /// @param template 模板类型。
  /// @param title 标题。
  /// @param desc 描述。
  /// @param icon 图标。
  const _TemplateDef({
    required this.template,
    required this.title,
    required this.desc,
    required this.icon,
  });
}
