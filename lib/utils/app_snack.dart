import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// SnackBar 语义类型
enum AppSnackType {
  /// 普通信息（深色底）
  info,

  /// 成功（绿色底）
  success,

  /// 失败/错误（红色底）
  error,
}

/// 全项目统一的底部提示（SnackBar）入口
///
/// WHY: 历史上各页面各自内联 `ScaffoldMessenger.showSnackBar`，样式、时长、
/// 防堆叠处理不一致；统一收敛到该类，保证提示位置、圆角、颜色和交互一致。
abstract final class AppSnack {
  /// 展示普通信息提示
  ///
  /// @param context 页面上下文
  /// @param message 提示文案
  /// @param actionLabel 右侧操作按钮文案（可选，如「撤销」）
  /// @param onAction 操作按钮点击回调
  /// @param duration 展示时长，默认 3 秒
  static void info(
    BuildContext context,
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
    Duration duration = const Duration(seconds: 3),
  }) {
    show(
      context,
      message,
      type: AppSnackType.info,
      actionLabel: actionLabel,
      onAction: onAction,
      duration: duration,
    );
  }

  /// 展示成功提示（绿色底）
  ///
  /// @param context 页面上下文
  /// @param message 提示文案
  /// @param actionLabel 右侧操作按钮文案（可选）
  /// @param onAction 操作按钮点击回调
  /// @param duration 展示时长，默认 3 秒
  static void success(
    BuildContext context,
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
    Duration duration = const Duration(seconds: 3),
  }) {
    show(
      context,
      message,
      type: AppSnackType.success,
      actionLabel: actionLabel,
      onAction: onAction,
      duration: duration,
    );
  }

  /// 展示失败提示（红色底）
  ///
  /// @param context 页面上下文
  /// @param message 提示文案
  /// @param actionLabel 右侧操作按钮文案（可选）
  /// @param onAction 操作按钮点击回调
  /// @param duration 展示时长，默认 3 秒
  static void error(
    BuildContext context,
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
    Duration duration = const Duration(seconds: 3),
  }) {
    show(
      context,
      message,
      type: AppSnackType.error,
      actionLabel: actionLabel,
      onAction: onAction,
      duration: duration,
    );
  }

  /// 按指定语义类型展示提示
  ///
  /// @param context 页面上下文
  /// @param message 提示文案
  /// @param type 语义类型，默认普通信息
  /// @param actionLabel 右侧操作按钮文案（可选）
  /// @param onAction 操作按钮点击回调
  /// @param duration 展示时长，默认 3 秒
  static void show(
    BuildContext context,
    String message, {
    AppSnackType type = AppSnackType.info,
    String? actionLabel,
    VoidCallback? onAction,
    Duration duration = const Duration(seconds: 3),
  }) {
    showOn(
      ScaffoldMessenger.of(context),
      message,
      type: type,
      actionLabel: actionLabel,
      onAction: onAction,
      duration: duration,
    );
  }

  /// 通过已有 [ScaffoldMessengerState] 展示提示
  ///
  /// WHY: 异步流程中会提前缓存 messenger，避免异步结束后 context 失效。
  ///
  /// @param messenger 目标 ScaffoldMessengerState
  /// @param message 提示文案
  /// @param type 语义类型，默认普通信息
  /// @param actionLabel 右侧操作按钮文案（可选）
  /// @param onAction 操作按钮点击回调
  /// @param duration 展示时长，默认 3 秒
  static void showOn(
    ScaffoldMessengerState messenger,
    String message, {
    AppSnackType type = AppSnackType.info,
    String? actionLabel,
    VoidCallback? onAction,
    Duration duration = const Duration(seconds: 3),
  }) {
    // WHY: 连续操作时旧提示只入队不消失，表现为底部提示长时间停留；
    // 项目规则要求展示前先关闭当前提示
    messenger.hideCurrentSnackBar();
    // WHY: Material 3 下带 action 的 floating SnackBar 存在内部定时器不触发
    // 的回归（表现为「已移入回收站」之类带撤销按钮的提示常驻不消失）。
    // 这里不依赖 SnackBar 内部 duration 定时器，而是用 showSnackBar 返回的
    // controller + Timer 主动 close，保证到点一定消失。
    final controller = messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: _background(type),
        behavior: SnackBarBehavior.floating,
        // WHY: 仍把 duration 传入，作为 Timer 的兜底与手势滑动等场景的一致时长
        duration: duration,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
        ),
        action: actionLabel == null
            ? null
            : SnackBarAction(
                label: actionLabel,
                textColor: AppTheme.neutral0,
                onPressed: onAction ?? () {},
              ),
      ),
    );
    Timer(duration, () {
      // WHY: controller.close() 在已关闭/已被替换时返回 false 且无副作用，
      // 不会误关后续新展示的提示
      controller.close();
    });
  }

  /// 根据语义类型返回背景色
  ///
  /// @param type 语义类型
  /// @return 提示条背景色
  static Color _background(AppSnackType type) {
    switch (type) {
      case AppSnackType.success:
        return AppTheme.successColor;
      case AppSnackType.error:
        return AppTheme.errorColor;
      case AppSnackType.info:
        return AppTheme.neutral800;
    }
  }
}
