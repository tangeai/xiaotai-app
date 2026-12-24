import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:thingconnect/app/app_theme.dart';

class AuthAgreementConsent extends StatelessWidget {
  const AuthAgreementConsent({
    required this.value,
    required this.onChanged,
    super.key,
  });

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Checkbox(
          value: value,
          onChanged: (next) => onChanged(next ?? false),
          visualDensity: VisualDensity.compact,
        ),
        Expanded(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              InkWell(
                onTap: () => onChanged(!value),
                child: const Text(
                  '我已阅读并同意',
                  style: TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ),
              AgreementLink(
                label: '《用户协议》',
                assetPath: 'assets/legal/terms_of_service_v1.md',
              ),
              const Text(
                '和',
                style: TextStyle(fontSize: 12, color: AppColors.muted),
              ),
              AgreementLink(
                label: '《隐私政策》',
                assetPath: 'assets/legal/privacy_policy_v1.md',
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class AgreementLink extends StatelessWidget {
  const AgreementLink({
    super.key,
    required this.label,
    required this.assetPath,
  });

  final String label;
  final String assetPath;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: () => showAgreement(context),
      style: TextButton.styleFrom(
        minimumSize: const Size(0, 30),
        padding: const EdgeInsets.symmetric(horizontal: 3),
        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
      child: Text(label),
    );
  }

  Future<void> showAgreement(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => FractionallySizedBox(
        heightFactor: 0.88,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(label, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: AppSpacing.md),
                Expanded(
                  child: FutureBuilder<String>(
                    future: rootBundle.loadString(assetPath),
                    builder: (context, snapshot) {
                      if (!snapshot.hasData) {
                        if (snapshot.hasError) {
                          return const Center(child: Text('协议加载失败，请稍后重试'));
                        }
                        return const Center(child: CircularProgressIndicator());
                      }
                      return Markdown(
                        data: _removeDocumentTitle(snapshot.data!),
                        selectable: true,
                        padding: EdgeInsets.zero,
                        styleSheet:
                            MarkdownStyleSheet.fromTheme(
                              Theme.of(context),
                            ).copyWith(
                              p: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(
                                    height: 1.65,
                                    color: AppColors.inkSoft,
                                  ),
                              h1: Theme.of(context).textTheme.headlineSmall,
                              h2: Theme.of(context).textTheme.titleLarge,
                              h3: Theme.of(context).textTheme.titleMedium,
                              tableHead: const TextStyle(
                                color: AppColors.ink,
                                fontWeight: FontWeight.w700,
                              ),
                              tableBody: const TextStyle(
                                color: AppColors.inkSoft,
                                fontSize: 13,
                              ),
                            ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _removeDocumentTitle(String markdown) {
  return markdown.replaceFirst(RegExp(r'^#\s+[^\n]+\n+'), '');
}
