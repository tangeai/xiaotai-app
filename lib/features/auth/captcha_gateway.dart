import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thingconnect/app/app_config.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/core/ui/app_snackbar.dart';
import 'package:thingconnect/features/auth/auth_models.dart';
import 'package:webview_flutter/webview_flutter.dart';

abstract interface class CaptchaGateway {
  Future<CaptchaToken?> verify(
    BuildContext context, {
    required String captchaId,
  });
}

class WebViewCaptchaGateway implements CaptchaGateway {
  const WebViewCaptchaGateway({required this.baseUri, this.viewBuilder});

  final Uri baseUri;
  final Widget Function(ValueChanged<String> receive)? viewBuilder;

  @override
  Future<CaptchaToken?> verify(
    BuildContext context, {
    required String captchaId,
  }) async {
    final route = ModalRoute.of(context);
    if (captchaId.trim().isEmpty || route == null || !route.isCurrent) {
      return null;
    }
    final result = Completer<CaptchaToken?>();
    LocalHistoryEntry? history;
    void finish([CaptchaToken? token]) {
      if (!result.isCompleted) result.complete(token);
    }

    void cancel() => finish();
    void checkRoute(AnimationStatus status) {
      if (!route.isCurrent ||
          route.animation?.status == AnimationStatus.reverse) {
        cancel();
      }
    }

    final entry = OverlayEntry(
      builder: (_) => _CaptchaDialog(
        captchaId: captchaId,
        baseUri: baseUri,
        viewBuilder: viewBuilder,
        onChallenge: () {
          if (result.isCompleted || !route.isCurrent) return;
          history = LocalHistoryEntry(
            onRemove: () {
              history = null;
              cancel();
            },
          );
          route.addLocalHistoryEntry(history!);
        },
        onError: () {
          if (!result.isCompleted && context.mounted && route.isCurrent) {
            AppSnackbar.showError(context, '安全验证失败或超时，请重试');
          }
          cancel();
        },
        onFinish: finish,
      ),
    );
    Overlay.of(context).insert(entry);
    route.animation?.addStatusListener(checkRoute);
    route.secondaryAnimation?.addStatusListener(checkRoute);
    try {
      final token = await result.future;
      return context.mounted && route.isCurrent ? token : null;
    } finally {
      route.animation?.removeStatusListener(checkRoute);
      route.secondaryAnimation?.removeStatusListener(checkRoute);
      history?.remove();
      entry.remove();
      entry.dispose();
    }
  }
}

class _CaptchaDialog extends StatefulWidget {
  const _CaptchaDialog({
    required this.captchaId,
    required this.baseUri,
    required this.viewBuilder,
    required this.onChallenge,
    required this.onError,
    required this.onFinish,
  });

  final String captchaId;
  final Uri baseUri;
  final Widget Function(ValueChanged<String>)? viewBuilder;
  final VoidCallback onChallenge;
  final VoidCallback onError;
  final ValueChanged<CaptchaToken?> onFinish;

  @override
  State<_CaptchaDialog> createState() => _CaptchaDialogState();
}

class _CaptchaDialogState extends State<_CaptchaDialog> {
  WebViewController? _controller;
  Timer? _timer;
  var _attempt = 0;
  var _finished = false;
  var _isLoading = true;
  var _visible = false;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  bool _active(int attempt) => mounted && !_finished && attempt == _attempt;

  Future<void> _start() async {
    final attempt = ++_attempt;
    _timer = Timer(const Duration(seconds: 20), () => _fail(attempt));
    if (widget.viewBuilder != null) return;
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
      await WidgetsBinding.instance.endOfFrame;
      if (!_active(attempt)) return;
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
          _isLoading = false;
        case 'challenge':
          if (_visible || _isLoading) return;
          widget.onChallenge();
          setState(() => _visible = true);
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
    _finished = true;
    _stop();
    widget.onError();
  }

  void _finish([CaptchaToken? token]) {
    if (_finished) return;
    _finished = true;
    _stop();
    widget.onFinish(token);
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
    final attempt = _attempt;
    return _viewport(
      context,
      child: ExcludeFocus(
        excluding: !_visible,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_visible)
              const ModalBarrier(
                key: ValueKey('captcha-barrier'),
                dismissible: false,
                color: Colors.black54,
              ),
            Dialog(
              key: const ValueKey('captcha-dialog'),
              insetPadding: const EdgeInsets.all(AppSpacing.lg),
              clipBehavior: Clip.antiAlias,
              child: SizedBox(
                width: 420,
                height: dialogHeight,
                child: Column(
                  children: [
                    SizedBox(
                      height: 56,
                      child: _visible
                          ? Row(
                              children: [
                                const SizedBox(width: AppSpacing.md),
                                Expanded(
                                  child: Text(
                                    '安全验证',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleMedium,
                                  ),
                                ),
                                IconButton(
                                  tooltip: '关闭',
                                  onPressed: () => _finish(),
                                  icon: const Icon(Icons.close_rounded),
                                ),
                              ],
                            )
                          : null,
                    ),
                    Expanded(
                      child:
                          widget.viewBuilder?.call(
                            (message) => _receive(attempt, message),
                          ) ??
                          (_controller == null
                              ? const SizedBox.shrink()
                              : WebViewWidget(controller: _controller!)),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _viewport(BuildContext context, {required Widget child}) {
    if (defaultTargetPlatform != TargetPlatform.iOS) {
      return Offstage(offstage: !_visible, child: child);
    }
    // Offstage skips painting, leaving WKWebView at 0×0. Keep the same
    // platform view composited and move it onscreen only for a challenge.
    return IgnorePointer(
      ignoring: !_visible,
      child: ExcludeSemantics(
        excluding: !_visible,
        child: Transform.translate(
          offset: _visible
              ? Offset.zero
              : Offset(0, -2 * MediaQuery.sizeOf(context).height),
          child: child,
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
  // SDK readiness and popup shells are not proof of an interactive task.
  // Observe render changes only for presentation, never for verification.
  let observer;
  let watching = false;
  const events = ['load', 'transitionend', 'animationend'];
  function stopWatching() {
    if (!watching) return;
    watching = false;
    observer.disconnect();
    for (const event of events) document.removeEventListener(event, inspect, true);
    window.removeEventListener('resize', inspect);
  }
  function visible(node) {
    if (!node || node.disabled || node.getAttribute('aria-disabled') === 'true') return false;
    const rect = node.getBoundingClientRect();
    if (rect.width <= 0 || rect.height <= 0) return false;
    for (let el = node; el; el = el.parentElement) {
      const style = getComputedStyle(el);
      if (style.display === 'none' || style.visibility === 'hidden' ||
          Number(style.opacity) === 0 || el.getAttribute('aria-hidden') === 'true') return false;
    }
    return true;
  }
  function usable(node) {
    if (!visible(node) || getComputedStyle(node).pointerEvents === 'none') return false;
    const r = node.getBoundingClientRect();
    const hit = document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2);
    return !!hit && node.contains(hit);
  }
  function loaded(img) {
    return visible(img) && img.complete && img.naturalWidth > 0;
  }
  function inspect() {
    if (done || !watching) return;
    for (const panel of document.querySelectorAll('.yidun_panel, .yidun_popup, .yidun')) {
      if (!visible(panel) || Array.from(panel.querySelectorAll(
        '.yidun_loading, .yidun_loadbox, [aria-busy="true"], [role="progressbar"]'
      )).some(visible)) continue;
      const image = panel.querySelector('.yidun_bg-img');
      const slider = panel.querySelector('.yidun_slider');
      const piece = panel.querySelector('.yidun_jigsaw');
      if (!loaded(image) || (piece && !loaded(piece))) continue;
      if (slider && visible(slider) ? !usable(slider) :
          !usable(panel.querySelector('.yidun_bg') || image)) continue;
      stopWatching();
      post('challenge');
      return;
    }
  }
  function watch() {
    observer = new MutationObserver(inspect);
    watching = true;
    observer.observe(document.body, {childList: true, attributes: true, subtree: true});
    for (const event of events) document.addEventListener(event, inspect, true);
    window.addEventListener('resize', inspect);
  }
  function dispose() {
    done = true;
    stopWatching();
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
        onReady: inspect,
        onShow: inspect,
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
          watch();
          sdk.verify();
          inspect();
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
