import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

/// 本地文件保存服务
///
/// WHY: 各导出入口（记账数据 CSV/TXT、报表图片、备份文件）都需要
/// 「保存到本地」能力，统一收敛到本服务，避免每个页面各自调用
/// FilePicker 造成参数（编码、扩展名、标题）不一致。
/// Android/iOS 必须传 bytes，由 file_picker 写入系统选择的位置；
/// Web 端会转为浏览器下载。
class FileSaveService {
  FileSaveService._();

  /// 让用户选择保存位置并把字节写入本地文件
  ///
  /// @param bytes 文件内容字节（Android/iOS 必传，Web 端忽略）
  /// @param fileName 建议文件名，必须包含扩展名
  /// @param dialogTitle 系统文件选择器的标题
  /// @param allowedExtensions 允许的扩展名列表（不含点），null 表示不限类型
  /// @return 保存成功返回实际路径（Web 端可能返回文件名）；用户取消返回 null
  /// @throws 平台不支持或写入失败时抛出异常，由调用方提示用户
  static Future<String?> saveBytes(
    Uint8List bytes,
    String fileName, {
    String dialogTitle = '保存文件',
    List<String>? allowedExtensions,
  }) async {
    debugPrint('[FileSave] 保存文件: $fileName (${bytes.length} bytes)');
    final String? result = await FilePicker.platform.saveFile(
      dialogTitle: dialogTitle,
      fileName: fileName,
      type: allowedExtensions == null ? FileType.any : FileType.custom,
      allowedExtensions: allowedExtensions,
      bytes: bytes,
    );
    debugPrint('[FileSave] 保存结果: $result');
    return result;
  }
}
