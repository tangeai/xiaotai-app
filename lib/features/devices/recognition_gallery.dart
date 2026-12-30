import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/features/devices/device_services.dart';

typedef PictureAction =
    Future<void> Function(
      Json item, {
      bool preview,
      Future<void> Function(Uint8List)? thumbnail,
    });

class RecognitionGallery extends StatelessWidget {
  const RecognitionGallery({
    super.key,
    required this.images,
    required this.canView,
    required this.canDownload,
    required this.busy,
    required this.transfer,
    required this.record,
  });
  final List<Json> images;
  final String record;
  final bool canView, canDownload, busy;
  final PictureAction transfer;
  @override
  Widget build(BuildContext context) {
    final sorted = [...images]
      ..sort(
        (a, b) => ((a['seq'] as int?) ?? 0).compareTo((b['seq'] as int?) ?? 0),
      );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!canView) const Text('当前不可查看原图'),
        if (canView || canDownload)
          LayoutBuilder(
            builder: (context, constraints) {
              final gap = (MediaQuery.sizeOf(context).width / 375 * 6).clamp(
                5.0,
                8.0,
              );
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final (index, item) in sorted.indexed)
                    SizedBox(
                      width: (constraints.maxWidth - 2 * gap) / 3 - .01,
                      child: _PictureTile(
                        key: ValueKey((
                          record,
                          item['media_id'],
                          item['expires_at'],
                          item['available'],
                          canView,
                          canDownload,
                        )),
                        item: item,
                        number: item['seq'] as int? ?? index + 1,
                        canView: canView,
                        canDownload: canDownload,
                        busy: busy,
                        transfer: transfer,
                      ),
                    ),
                ],
              );
            },
          ),
      ],
    );
  }
}

class _PictureTile extends StatefulWidget {
  const _PictureTile({
    super.key,
    required this.item,
    required this.number,
    required this.canView,
    required this.canDownload,
    required this.busy,
    required this.transfer,
  });
  final Json item;
  final int number;
  final bool canView, canDownload, busy;
  final PictureAction transfer;
  @override
  State<_PictureTile> createState() => _PictureTileState();
}

class _PictureTileState extends State<_PictureTile> {
  ui.Image? thumbnail;
  bool loading = false;
  Timer? expiry;
  DateTime? get deadline => DateTime.tryParse('${widget.item['expires_at']}');
  bool get available =>
      widget.item['available'] == true &&
      widget.item['media_id'] is int &&
      (widget.item['expires_at'] == null ||
          (deadline?.isAfter(DateTime.now()) ?? false));
  @override
  void initState() {
    super.initState();
    if (available && deadline != null) {
      expiry = Timer(deadline!.difference(DateTime.now()), () {
        if (!mounted) return;
        setState(() {
          thumbnail?.dispose();
          thumbnail = null;
        });
      });
    }
  }

  @override
  void dispose() {
    expiry?.cancel();
    thumbnail?.dispose();
    super.dispose();
  }

  // The API has no thumbnail variant. Decode only the individual image requested
  // by the user and keep a small raster for this sheet's lifetime.
  Future<void> remember(Uint8List bytes) async {
    if (!mounted || !available || !widget.canView) return;
    final codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: 256,
      allowUpscaling: false,
    );
    try {
      final frame = await codec.getNextFrame();
      if (!mounted || !available || !widget.canView) {
        frame.image.dispose();
        return;
      }
      setState(() {
        thumbnail?.dispose();
        thumbnail = frame.image;
      });
    } finally {
      codec.dispose();
    }
  }

  Future<void> view() async {
    if (!available || !widget.canView || loading || widget.busy) return;
    setState(() => loading = true);
    try {
      await widget.transfer(
        widget.item,
        preview: true,
        thumbnail: thumbnail == null ? remember : null,
      );
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.item;
    final number = widget.number;
    final dims = data['width'] != null && data['height'] != null
        ? '${data['width']}×${data['height']}'
        : '${data['container'] ?? ''}'.toUpperCase();
    final size = data['file_bytes'];
    final info = [
      dims,
      recordBytes(size),
    ].where((s) => s.isNotEmpty).join(' · ');
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AspectRatio(
          aspectRatio: 1,
          child: Material(
            color: AppColors.controlSurface,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(6),
              side: const BorderSide(color: AppColors.line),
            ),
            child: Semantics(
              label: !available
                  ? '图片 $number 已清理或过期'
                  : widget.canView
                  ? '查看原图 $number'
                  : '图片 $number 仅可下载',
              onTap: available && widget.canView && !widget.busy ? view : null,
              button: true,
              enabled: available && widget.canView && !widget.busy,
              excludeSemantics: true,
              child: InkWell(
                onTap: available && widget.canView && !widget.busy
                    ? view
                    : null,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (thumbnail != null && available && widget.canView)
                      RawImage(image: thumbnail, fit: BoxFit.cover)
                    else
                      Center(
                        child: loading
                            ? const SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(
                                !available
                                    ? '已清理或过期'
                                    : widget.canView
                                    ? '点击查看'
                                    : '仅可下载',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.muted,
                                ),
                                textAlign: TextAlign.center,
                              ),
                      ),
                    Positioned(
                      top: 3,
                      left: 3,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: const Color(0xad141e26),
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          child: Text(
                            '#$number',
                            style: const TextStyle(
                              fontSize: 10,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Row(
            children: [
              Expanded(
                child: Tooltip(
                  message: info,
                  child: Text(
                    info.replaceFirst(' · ', '\n'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.muted,
                    ),
                  ),
                ),
              ),
              if (available && widget.canDownload)
                Semantics(
                  label: '导出原图 $number',
                  button: true,
                  child: TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(38, 24),
                      tapTargetSize: MaterialTapTargetSize.padded,
                      backgroundColor: AppColors.primarySoft,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                        side: const BorderSide(color: AppColors.brandBorder),
                      ),
                      padding: EdgeInsets.zero,
                    ),
                    onPressed: widget.busy ? null : () => widget.transfer(data),
                    child: const Text(
                      '原图',
                      style: TextStyle(fontSize: 11, color: AppColors.brandInk),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
