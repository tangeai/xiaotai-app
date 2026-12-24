import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thingconnect/core/network/api_failure.dart';
import 'package:thingconnect/core/ui/app_error_view.dart';

class AppAsyncView<T> extends StatelessWidget {
  const AppAsyncView({
    required this.value,
    required this.data,
    this.onRetry,
    super.key,
  });

  final AsyncValue<T> value;
  final Widget Function(T value) data;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return value.when(
      data: data,
      error: (error, stackTrace) => AppErrorView(
        message: error is AppFailure ? error.message : '加载失败，请稍后重试',
        onRetry: onRetry,
      ),
      loading: () => const Center(child: CircularProgressIndicator()),
    );
  }
}
