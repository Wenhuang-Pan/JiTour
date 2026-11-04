import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:intl/intl.dart';

import '../services/ai_analysis_service.dart';
import '../services/file_save_service.dart';
import '../services/image_share_service.dart';
import '../theme/app_theme.dart';
import '../utils/app_snack.dart';
import '../widgets/markdown_view.dart';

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
      final text = await AiAnalysisService.analyze(template: template);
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

  /// 将分析结果卡片导出为 PNG 图片
  ///
  /// WHY: 用 RepaintBoundary.toImage 直接重放已渲染的 Markdown 结果，
  /// 无需引入额外截图依赖；生成后按 [share] 决定保存本地或调起系统分享
  /// 面板（Android 分享面板含微信入口）。
  ///
  /// @param share true 调起系统分享面板；false 保存到本地
  Future<void> _exportResultImage({required bool share}) async {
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

      if (share) {
        final bool ok = await ImageShareService.sharePngBytes(
          bytes,
          fileName,
          subject: '记途 AI 账单分析',
        );
        if (!mounted) return;
        _showSnack(
          ok ? '已调起分享面板，可选择微信发送' : '分享失败：当前平台不支持分享',
          isError: !ok,
        );
      } else {
        final String? savedPath = await FileSaveService.saveBytes(
          bytes,
          fileName,
          dialogTitle: '保存分析结果图片',
          allowedExtensions: ['png'],
        );
        if (!mounted) return;
        if (savedPath != null) {
          _showSnack('图片已保存：$savedPath', isError: false);
        }
      }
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
              tooltip: '保存图片到本地',
              onPressed: _isExporting
                  ? null
                  : () => _exportResultImage(share: false),
              icon: const Icon(Icons.download_rounded),
            ),
            IconButton(
              tooltip: '分享图片（可发送到微信）',
              onPressed:
                  _isExporting ? null : () => _exportResultImage(share: true),
              icon: const Icon(Icons.share_rounded),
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
                  '生成时间 ${DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now())}',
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
