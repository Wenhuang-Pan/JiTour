import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../services/file_save_service.dart';
import '../services/image_share_service.dart';
import '../theme/app_theme.dart';
import '../utils/app_snack.dart';

/// 导出图片预览页
///
/// WHY: 导出图片先在页内查看效果，再决定是否保存/分享，
/// 避免用户盲目保存后发现内容不符；保存与分享逻辑统一收敛在此页。
class ImagePreviewScreen extends StatelessWidget {
  /// 待预览的 PNG 字节
  final Uint8List imageBytes;

  /// 建议保存文件名（含扩展名）
  final String fileName;

  /// 分享面板的主题文案
  final String shareSubject;

  /// 保存时系统文件选择器的标题
  final String saveDialogTitle;

  /// 构造图片预览页
  ///
  /// @param imageBytes PNG 字节
  /// @param fileName 建议文件名
  /// @param shareSubject 分享主题
  /// @param saveDialogTitle 保存对话框标题
  const ImagePreviewScreen({
    super.key,
    required this.imageBytes,
    required this.fileName,
    this.shareSubject = '记途导出图片',
    this.saveDialogTitle = '保存图片',
  });

  /// 保存到本地
  Future<void> _save(BuildContext context) async {
    try {
      final String? savedPath = await FileSaveService.saveBytes(
        imageBytes,
        fileName,
        dialogTitle: saveDialogTitle,
        allowedExtensions: ['png'],
      );
      if (!context.mounted) return;
      if (savedPath != null) {
        AppSnack.success(context, '图片已保存：$savedPath');
      }
    } catch (e) {
      // WHY: 异常发生在 await 之后，使用 context 前须校验 mounted
      if (!context.mounted) return;
      AppSnack.error(context, '保存失败: $e');
    }
  }

  /// 调起系统分享面板
  Future<void> _share(BuildContext context) async {
    try {
      final bool ok = await ImageShareService.sharePngBytes(
        imageBytes,
        fileName,
        subject: shareSubject,
      );
      if (!context.mounted) return;
      AppSnack.show(
        context,
        ok ? '已调起分享面板，可选择微信发送' : '当前平台不支持分享',
        type: ok ? AppSnackType.success : AppSnackType.error,
      );
    } catch (e) {
      if (!context.mounted) return;
      AppSnack.error(context, '分享失败: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('预览图片'),
        elevation: 0,
      ),
      body: SafeArea(
        child: Column(
          children: [
            // WHY: InteractiveViewer 支持双指缩放，长图也能看清细节
            Expanded(
              child: Container(
                width: double.infinity,
                color: Theme.of(context).scaffoldBackgroundColor,
                padding: const EdgeInsets.all(AppTheme.spaceMedium),
                child: InteractiveViewer(
                  maxScale: 5.0,
                  child: Image.memory(
                    imageBytes,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
            // 底部操作区
            Container(
              padding: const EdgeInsets.all(AppTheme.spaceMedium),
              decoration: BoxDecoration(
                color: AppTheme.getCardColor(context),
                border: const Border(
                  top: BorderSide(color: AppTheme.neutral200),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _save(context),
                      icon: const Icon(Icons.download_rounded),
                      label: const Text('保存到本地'),
                    ),
                  ),
                  const SizedBox(width: AppTheme.spaceMedium),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => _share(context),
                      icon: const Icon(Icons.share_rounded),
                      label: const Text('分享'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
