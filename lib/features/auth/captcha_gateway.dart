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
  WebViewController? _controller;
  Timer? _timer;
  var _attempt = 0;
  var _finished = false;
  var _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  bool _active(int attempt) => mounted && !_finished && attempt == _attempt;

  Future<void> _start() async {
    final attempt = ++_attempt;
    _timer = Timer(const Duration(seconds: 20), () => _fail(attempt));
    try {
      final controller = WebViewController();
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await controller.addJavaScriptChannel(
        'CaptchaBridge',
        onMessageReceived: (message) => _receive(attempt, message.message),
      );
      final origin = widget.baseUri.resolve('/').toString();
      await controller.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) =>
              !request.isMainFrame ||
                  request.url == origin ||
                  request.url == 'about:blank'
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
        ),
      );
      if (!_active(attempt)) return;
      setState(() => _controller = controller);
      final id = jsonEncode(widget.captchaId).replaceAll('<', r'\u003c');
      await controller.loadHtmlString(
        _captchaHtml.replaceFirst('__WEB_ID__', id),
        baseUrl: origin,
      );
    } on Object {
      _fail(attempt);
    }
  }

  void _receive(int attempt, String message) {
    if (!_active(attempt)) return;
    try {
      final data = jsonDecode(message);
      if (data is! Map) {
        _fail(attempt);
        return;
      }
      switch (data['type']) {
        case 'ready':
          if (!_isLoading) return;
          _timer?.cancel();
          _timer = Timer(const Duration(minutes: 2), () => _fail(attempt));
          setState(() => _isLoading = false);
        case 'success':
          final value = data['validate'];
          if (value is! String || value.trim().isEmpty) {
            _fail(attempt);
            return;
          }
          _finish(CaptchaToken(captchaId: widget.captchaId, validate: value));
        case 'close':
          _finish();
        default:
          _fail(attempt);
      }
    } on FormatException {
      _fail(attempt);
    }
  }

  void _stop() {
    ++_attempt;
    _timer?.cancel();
    final controller = _controller;
    _controller = null;
    if (controller != null) unawaited(_destroy(controller));
  }

  Future<void> _destroy(WebViewController controller) async {
    try {
      await controller.runJavaScript('window.disposeCaptcha?.();');
    } on Object {
      // The platform view may already have been removed.
    }
  }

  void _fail(int attempt) {
    if (!_active(attempt)) return;
    _stop();
    setState(() {
      _isLoading = false;
      _errorMessage = '安全验证失败或超时，请重试';
    });
  }

  void _finish([CaptchaToken? token]) {
    if (_finished || ModalRoute.of(context)?.isCurrent != true) return;
    _finished = true;
    _stop();
    Navigator.of(context).pop(token);
  }

  void _retry() {
    if (_finished || _errorMessage == null) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    unawaited(_start());
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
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
                    onPressed: () => _finish(),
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
                  if (_controller case final controller?)
                    WebViewWidget(
                      key: ObjectKey(controller),
                      controller: controller,
                    ),
                  if (_isLoading)
                    const Center(child: CircularProgressIndicator()),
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

// The SDK can verify silently. Only callbacks determine the outcome.
const _captchaHtml = r'''
<!doctype html>
<html><head>
<meta name="viewport" content="width=device-width, initial-scale=1">
</head><body>
<div id="captcha-mount"></div>
<script>
(function () {
  let instance;
  let done = false;
  function post(type, validate) {
    CaptchaBridge.postMessage(JSON.stringify({type, validate}));
  }
  function dispose() {
    done = true;
    const current = instance;
    instance = null;
    if (current && current.destroy) {
      Promise.resolve().then(() => current.destroy()).catch(() => {});
    }
  }
  window.disposeCaptcha = dispose;
  function finish(type, value) {
    if (done) return;
    dispose();
    post(type, value);
  }
  const fail = () => finish('error');
  const script = document.createElement('script');
  script.src = 'https://cstaticdun.126.net/load.min.js';
  script.onerror = fail;
  script.onload = function () {
    if (done) return;
    try {
      window.initNECaptcha({
        captchaId: __WEB_ID__,
        element: '#captcha-mount',
        mode: 'popup',
        apiVersion: 2,
        width: Math.min(320, innerWidth - 24) + 'px',
        lang: 'zh-CN',
        onClose: () => finish('close'),
        onVerify: (error, data) => {
          const value = data && data.validate;
          if (error || typeof value !== 'string' || !value.trim()) return fail();
          finish('success', value);
        }
      }, function (sdk) {
        if (done) { sdk.destroy?.(); return; }
        if (instance) return;
        instance = sdk;
        try {
          post('ready');
          sdk.verify();
        } catch (_) { fail(); }
      }, fail);
    } catch (_) { fail(); }
  };
  document.head.appendChild(script);
})();
</script></body></html>
''';

final captchaGatewayProvider = Provider<CaptchaGateway>((ref) {
  return WebViewCaptchaGateway(
    baseUri: ref.watch(appConfigProvider).apiBaseUri,
  );
});
