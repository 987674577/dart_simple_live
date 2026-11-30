import 'dart:collection';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:get/get.dart';
import 'package:simple_live_app/modules/mine/account/douyin/qr_login_controller.dart';

class DouyinQrLoginPage extends GetView<DouyinQrLoginController> {
  const DouyinQrLoginPage({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("抖音扫码登录"),
        actions: [
          IconButton(
            tooltip: "刷新二维码",
            onPressed: controller.reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                // WebView 保持全尺寸可见，避免二维码轮询被系统节流。
                Obx(
                  () => controller.showWebView.value
                      ? InAppWebView(
                          onWebViewCreated: controller.onWebViewCreated,
                          onLoadStart: (_, __) => controller.onLoadStart(),
                          onLoadStop: (_, __) => controller.onLoadStop(),
                          initialUserScripts: UnmodifiableListView([
                            UserScript(
                              source: DouyinQrLoginController.captureUserScript,
                              injectionTime:
                                  UserScriptInjectionTime.AT_DOCUMENT_START,
                            ),
                          ]),
                          initialSettings: InAppWebViewSettings(
                            userAgent:
                                "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
                                "(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
                            thirdPartyCookiesEnabled: true,
                            sharedCookiesEnabled: true,
                            javaScriptEnabled: true,
                            domStorageEnabled: true,
                            mediaPlaybackRequiresUserGesture: true,
                            supportZoom: false,
                            disallowOverScroll: true,
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                _buildQrOverlay(context),
              ],
            ),
          ),
          _buildStatusBar(context),
        ],
      ),
    );
  }

  Widget _buildQrOverlay(BuildContext context) {
    final theme = Theme.of(context);
    return Obx(() {
      if (controller.status.value == DouyinQrLoginStatus.success) {
        return ColoredBox(
          color: theme.scaffoldBackgroundColor,
          child: SafeArea(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.check_circle,
                    size: 64,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(height: 16),
                  Text("抖音登录成功", style: theme.textTheme.titleLarge),
                  const SizedBox(height: 8),
                  Text(
                    controller.savedName.value.isEmpty
                        ? "登录信息已保存"
                        : controller.savedName.value,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: controller.finish,
                    child: const Text("完成"),
                  ),
                ],
              ),
            ),
          ),
        );
      }
      if (!controller.showOverlay.value) {
        return const SizedBox.shrink();
      }
      final qr = controller.qrImageBase64.value;
      final loading = controller.status.value == DouyinQrLoginStatus.loading;
      return ColoredBox(
        color: theme.scaffoldBackgroundColor,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.08),
                          blurRadius: 18,
                        ),
                      ],
                    ),
                    child: _buildQrImage(qr),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    loading || qr == null ? "正在获取二维码…" : "打开抖音 App 扫一扫",
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    "扫码后在手机上确认，登录状态会自动保存",
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (!loading && qr == null) ...[
                    const SizedBox(height: 14),
                    FilledButton.tonal(
                      onPressed: controller.reload,
                      child: const Text("刷新二维码"),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    });
  }

  Widget _buildQrImage(String? src) {
    if (src == null || src.isEmpty) {
      return const SizedBox(
        width: 236,
        height: 236,
        child: Center(
          child: SizedBox(
            width: 26,
            height: 26,
            child: CircularProgressIndicator(strokeWidth: 2.4),
          ),
        ),
      );
    }
    try {
      final payload =
          src.contains(",") ? src.substring(src.indexOf(",") + 1) : src;
      return Image.memory(
        base64Decode(payload.replaceAll(RegExp(r"\s+"), "")),
        width: 236,
        height: 236,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) => const SizedBox(
          width: 236,
          height: 236,
          child: Center(child: Text("二维码解析失败")),
        ),
      );
    } catch (_) {
      return const SizedBox(
        width: 236,
        height: 236,
        child: Center(child: Text("二维码解析失败")),
      );
    }
  }

  Widget _buildStatusBar(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerLowest,
      child: SafeArea(
        top: false,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: Obx(() {
            final loading =
                controller.status.value == DouyinQrLoginStatus.loading;
            final text = controller.statusText.value.isEmpty
                ? "使用抖音 App 扫码登录，确认后自动保存"
                : controller.statusText.value;
            return Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (loading) ...[
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    text,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            );
          }),
        ),
      ),
    );
  }
}
