import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thingconnect/app/app_config.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/features/auth/auth_models.dart';
import 'package:webview_flutter/webview_flutter.dart';

abstract interface class CaptchaGateway {
  Future<CaptchaToken?> verify(
    BuildContext context, {
    required String captchaId,
  });
}

class WebViewCaptchaGateway implements CaptchaGateway {
  const WebViewCaptchaGateway({required this.baseUri});

  final Uri baseUri;

  @override
  Future<CaptchaToken?> verify(
    BuildContext context, {
    required String captchaId,
  }) {
    return showDialog<CaptchaToken>(
      context: context,
      barrierDismissible: false,
      builder: (context) =>
          _CaptchaDialog(captchaId: captchaId, baseUri: baseUri),
    );
  }
}

class _CaptchaDialog extends StatefulWidget {
  const _CaptchaDialog({required this.captchaId, required this.baseUri});

  final String captchaId;
  final Uri baseUri;

  @override
  State<_CaptchaDialog> createState() => _CaptchaDialogState();
}

class _CaptchaDialogState extends State<_CaptchaDialog> {
  late final WebViewController _controller;
  var _isLoading = true;
  var _isReady = false;
  var _pagePrepared = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(AppColors.surface)
      ..addJavaScriptChannel(
        'CaptchaBridge',
        onMessageReceived: _handleBridgeMessage,
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (progress) {
            if (mounted && progress == 100) {
              setState(() => _isLoading = false);
            }
          },
          onPageFinished: (_) {
            if (!_pagePrepared) {
              _pagePrepared = true;
              unawaited(_prepareCaptchaPage());
            }
          },
        ),
      );
    unawaited(_loadCaptcha());
  }

  Future<void> _loadCaptcha() async {
    try {
      await _controller.clearLocalStorage();
      await _controller.loadRequest(widget.baseUri.resolve('/login'));
    } on Object {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = '人机验证加载失败，请检查网络后重试';
        });
      }
    }
  }

  Future<void> _prepareCaptchaPage() async {
    try {
      await _controller.runJavaScript(_captchaBootstrapScript);
    } on Object {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = '人机验证初始化失败，请重试';
        });
      }
    }
  }

  void _handleBridgeMessage(JavaScriptMessage message) {
    try {
      final decoded = jsonDecode(message.message);
      if (decoded is! Map) {
        return;
      }
      final type = decoded['type']?.toString();
      if (type == 'ready') {
        if (mounted) {
          setState(() {
            _isLoading = false;
            _isReady = true;
            _errorMessage = null;
          });
        }
        return;
      }
      if (type == 'error') {
        if (mounted) {
          setState(() {
            _isLoading = false;
            _isReady = false;
            _errorMessage = decoded['message']?.toString() ?? '人机验证失败，请重试';
          });
        }
        return;
      }
      if (type != 'success' || !mounted) {
        return;
      }
      final validate = decoded['validate']?.toString() ?? '';
      if (validate.isEmpty) {
        setState(() => _errorMessage = '人机验证结果无效，请重试');
        return;
      }
      Navigator.of(context).pop(
        CaptchaToken(
          captchaId: widget.captchaId,
          validate: validate,
          user: decoded['user']?.toString() ?? '',
        ),
      );
    } on Object {
      if (mounted) {
        setState(() => _errorMessage = '人机验证结果解析失败，请重试');
      }
    }
  }

  Future<void> _retry() async {
    setState(() {
      _isLoading = true;
      _isReady = false;
      _errorMessage = null;
    });
    try {
      await _controller.runJavaScript('window.startCaptcha();');
    } on Object {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = '人机验证加载失败，请检查网络后重试';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final availableHeight = MediaQuery.sizeOf(context).height - 80;
    final dialogHeight = availableHeight.clamp(360.0, 560.0);
    return Dialog(
      insetPadding: const EdgeInsets.all(AppSpacing.lg),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 420,
        height: dialogHeight,
        child: Column(
          children: <Widget>[
            SizedBox(
              height: 56,
              child: Row(
                children: <Widget>[
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(
                      '安全验证',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                  const SizedBox(width: 4),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: Stack(
                children: <Widget>[
                  WebViewWidget(controller: _controller),
                  if (_isLoading)
                    const Align(
                      alignment: Alignment.topCenter,
                      child: LinearProgressIndicator(minHeight: 2),
                    ),
                  if (_isReady && _errorMessage == null)
                    Align(
                      alignment: Alignment.topCenter,
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                        ),
                        color: AppColors.primarySoft,
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                '请按页面提示完成验证',
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: AppColors.primary,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ),
                            TextButton(
                              onPressed: _retry,
                              child: const Text('重新验证'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (_errorMessage case final message?)
                    ColoredBox(
                      color: AppColors.surface,
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.xl),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              const Icon(
                                Icons.shield_outlined,
                                size: 36,
                                color: AppColors.muted,
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              Text(
                                message,
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                              const SizedBox(height: AppSpacing.md),
                              OutlinedButton.icon(
                                onPressed: _retry,
                                icon: const Icon(
                                  Icons.refresh_rounded,
                                  size: 18,
                                ),
                                label: const Text('重新加载'),
                              ),
                            ],
                          ),
                        ),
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

const _captchaBootstrapScript = r'''
(function() {
  document.documentElement.style.background = '#ffffff';
  document.body.style.background = '#ffffff';
  const header = document.querySelector('header');
  const main = document.querySelector('main');
  if (header) header.style.display = 'none';
  if (main) main.style.display = 'none';

  window.thingConnectCaptchaPost = function(payload) {
    CaptchaBridge.postMessage(JSON.stringify(payload));
  };

  _submitLoginWithToken = function(token) {
    thingConnectCaptchaPost({
      type: 'success',
      validate: token && token.validate ? token.validate : '',
      user: token && token.user ? token.user : ''
    });
  };

  window.startCaptcha = async function() {
    try {
      if (captchaInitPromise && !(await captchaInitPromise)) {
        thingConnectCaptchaPost({
          type: 'error',
          message: '安全验证配置加载失败'
        });
        return;
      }
      if (!CAPTCHA_ID) {
        thingConnectCaptchaPost({
          type: 'error',
          message: '安全验证配置无效'
        });
        return;
      }
      const instance = await waitForCaptcha(
        () => loginCaptchaIns,
        setupLoginCaptcha
      );
      thingConnectCaptchaPost({type: 'ready'});
      instance.refresh();
      instance.verify();
      window.setTimeout(function() {
        const visibleCaptcha = Array.from(
          document.querySelectorAll('[class*="yidun"]')
        ).some(function(element) {
          const rect = element.getBoundingClientRect();
          const style = window.getComputedStyle(element);
          return rect.width > 100 &&
            rect.height > 40 &&
            style.display !== 'none' &&
            style.visibility !== 'hidden';
        });
        if (!visibleCaptcha) {
          thingConnectCaptchaPost({
            type: 'error',
            message: '安全验证内容未显示，请重新加载'
          });
        }
      }, 2500);
    } catch (_) {
      thingConnectCaptchaPost({
        type: 'error',
        message: '安全验证初始化失败'
      });
    }
  };

  window.startCaptcha();
})();
''';

final captchaGatewayProvider = Provider<CaptchaGateway>((ref) {
  return WebViewCaptchaGateway(
    baseUri: ref.watch(appConfigProvider).apiBaseUri,
  );
});
