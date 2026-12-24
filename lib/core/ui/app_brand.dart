import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:thingconnect/app/app_theme.dart';

class AppBrandMark extends StatelessWidget {
  const AppBrandMark({this.size = 32, super.key});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: SvgPicture.asset(
        'assets/branding/pure_logo.svg',
        width: size,
        height: size,
        fit: BoxFit.contain,
        semanticsLabel: '探鸽品牌标志',
      ),
    );
  }
}

class AppBrand extends StatelessWidget {
  const AppBrand({
    this.markSize = 32,
    this.textSize,
    this.showAttribution = false,
    super.key,
  });

  final double markSize;
  final double? textSize;
  final bool showAttribution;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        AppBrandMark(size: markSize),
        const SizedBox(width: 9),
        Flexible(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'XiaoTai.Chat',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  color: AppColors.ink,
                  fontSize: textSize ?? (markSize <= 28 ? 16 : 18),
                  fontWeight: FontWeight.w700,
                  height: 1.05,
                  letterSpacing: -0.35,
                ),
              ),
              if (showAttribution) ...<Widget>[
                const SizedBox(height: 2),
                const Text(
                  'by tange.ai',
                  maxLines: 1,
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    color: AppColors.subtle,
                    fontSize: 9,
                    height: 1,
                    letterSpacing: 0.25,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
