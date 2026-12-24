import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:thingconnect/core/network/api_client.dart';
import 'package:thingconnect/features/devices/device_services.dart';
import 'package:thingconnect/features/devices/recognition_gallery.dart';

bool mediaAvailable(Json item, DateTime now) {
  final expiry = item['expires_at'];
  return item['available'] == true &&
      item['media_id'] is int &&
      (expiry == null || (DateTime.tryParse('$expiry')?.isAfter(now) ?? false));
}

Uri signedMediaUri(Json data) {
  final uri = Uri.parse(data['url'] as String);
  if (uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      !(DateTime.tryParse('${data['expires_at']}')?.isAfter(DateTime.now()) ??
          false)) {
    throw const FormatException();
  }
  return uri;
}

class RecognitionMedia extends ConsumerStatefulWidget {
  const RecognitionMedia({
    required this.path,
    required this.detail,
    this.transcript,
    super.key,
  });
  final Widget Function(void Function(int)? seek)? transcript;
  final String path;
  final Json detail;
  @override
  ConsumerState<RecognitionMedia> createState() => _MediaState();
}

class _MediaState extends ConsumerState<RecognitionMedia>
    with WidgetsBindingObserver {
  AudioPlayer? player;
  final cancel = CancelToken();
  bool busy = false;
  bool exporting = false;
  String? error;
  int? playing;
  int epoch = 0;
  VoidCallback? checkPreview;
  @override
  void didUpdateWidget(RecognitionMedia oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      checkPreview?.call();
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    epoch++;
    cancel.cancel();
    unawaited(player?.dispose());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && player != null) {
      epoch++;
      unawaited(player?.stop());
      setState(() {
        playing = null;
        if (!exporting) busy = false;
      });
    }
  }

  Future<Uri> signed(Json item, String disposition) async {
    if (!mediaAvailable(item, DateTime.now())) throw const FormatException();
    final data = await ref
        .read(deviceServicesProvider)
        .read(
          '${widget.path}/media/${item['media_id']}/url',
          query: {'disposition': disposition},
        );
    return signedMediaUri(data);
  }

  Future<void> toggle(Json item, {int? startMs}) async {
    if (busy) return;
    final id = item['media_id'] as int;
    final generation = ++epoch;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final audio = player ??= AudioPlayer();
      if (startMs == null && playing == id && audio.playing) {
        await audio.pause();
        return;
      }
      if (playing != id) {
        await audio.stop();
        if (!mounted || generation != epoch) return;
        playing = null;
        final uri = await signed(item, 'inline');
        if (!mounted || generation != epoch) return;
        await audio.setUrl(uri.toString());
        if (!mounted || generation != epoch) return;
        playing = id;
      } else if (audio.processingState == ProcessingState.completed) {
        await audio.seek(Duration.zero);
      }
      if (!mounted || generation != epoch) return;
      if (startMs != null) await audio.seek(Duration(milliseconds: startMs));
      if (!mounted || generation != epoch) return;
      setState(() => busy = false);
      if (!audio.playing) await audio.play();
      if (mounted &&
          generation == epoch &&
          audio.processingState == ProcessingState.completed) {
        playing = null;
      }
    } catch (_) {
      if (generation == epoch) {
        playing = null;
        error = '音频暂不可用，请检查权限和有效期后重试';
      }
    } finally {
      if (mounted && generation == epoch) setState(() => busy = false);
    }
  }

  Future<void> transfer({
    Json? item,
    bool preview = false,
    Future<void> Function(Uint8List)? thumbnail,
  }) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    exporting = true;
    final pdf = item == null;
    final image = item?['media_type'] == 'image';
    final record = widget.path;
    bool authorized() {
      if (!mounted || record != widget.path) return false;
      if (!image) return true;
      final caps = object(widget.detail['capabilities'] ?? {});
      if (caps[preview ? 'view_media_enabled' : 'download_media_enabled'] !=
          true) {
        return false;
      }
      return rows(widget.detail['media'] ?? []).any(
        (m) =>
            m['role'] == 'source' &&
            m['media_type'] == 'image' &&
            m['media_id'] == item!['media_id'] &&
            mediaAvailable(m, DateTime.now()),
      );
    }

    // Signed storage URLs must never pass through the account interceptor.
    final remote = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 40),
      ),
    );
    try {
      if (!authorized()) throw const FormatException();
      final dio = pdf ? ref.read(dioProvider) : remote;
      final url = pdf
          ? '${widget.path}/export?format=pdf'
          : (await signed(item, preview ? 'inline' : 'attachment')).toString();
      if (!authorized()) throw const FormatException();
      final result = await dio.get<ResponseBody>(
        url,
        cancelToken: cancel,
        options: Options(
          responseType: ResponseType.stream,
          followRedirects: false,
        ),
      );
      final body = result.data!;
      final type = result.headers.value('content-type') ?? '';
      if (pdf
          ? !type.startsWith('application/pdf')
          : !(type.startsWith(image ? 'image/' : 'audio/') ||
                type.startsWith('application/octet-stream'))) {
        throw const FormatException();
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in body.stream) {
        if (!mounted) return;
        if (image && !authorized()) throw const FormatException();
        if (bytes.length + chunk.length > 64 * 1024 * 1024) {
          error = '文件超过 64 MB，暂不支持在 App 内打开';
          return;
        }
        bytes.add(chunk);
      }
      if (!authorized() || bytes.isEmpty) throw const FormatException();
      if (preview) {
        final data = bytes.takeBytes();
        await thumbnail?.call(data);
        if (!mounted || !authorized()) throw const FormatException();
        final imageProvider = ResizeImage(
          MemoryImage(data),
          width: 2048,
          allowUpscaling: false,
        );
        final route = DialogRoute<void>(
          context: context,
          builder: (context) => Dialog.fullscreen(
            backgroundColor: Colors.black,
            child: SafeArea(
              child: Column(
                children: [
                  const Align(
                    alignment: Alignment.centerRight,
                    child: CloseButton(color: Colors.white),
                  ),
                  Expanded(
                    child: InteractiveViewer(
                      maxScale: 6,
                      child: Center(
                        child: Image(
                          image: imageProvider,
                          errorBuilder: (_, _, _) => const Text(
                            '原图加载失败，请重试',
                            style: TextStyle(color: Colors.white),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        void closePreview() {
          if (route.isActive) route.navigator?.removeRoute(route);
        }

        checkPreview = () {
          if (!authorized()) closePreview();
        };
        final deadline = DateTime.tryParse('${item?['expires_at']}');
        final expiry = deadline == null
            ? null
            : Timer(deadline.difference(DateTime.now()), closePreview);
        try {
          await Navigator.of(context).push(route);
        } finally {
          expiry?.cancel();
          checkPreview = null;
          await imageProvider.evict();
        }
        return;
      }
      final ext = pdf
          ? 'pdf'
          : image
          ? switch (type.split(';').first) {
              'image/png' => 'png',
              'image/webp' => 'webp',
              'image/gif' => 'gif',
              _ => 'jpg',
            }
          : switch (item['container']) {
              'mp3' => 'mp3',
              'wav' => 'wav',
              'mp4' || 'm4a' => 'm4a',
              'aac' => 'aac',
              'ogg' => 'ogg',
              _ => 'audio',
            };
      final saved = await FilePicker.platform.saveFile(
        fileName:
            '${image ? 'image' : 'meeting'}-${DateTime.now().millisecondsSinceEpoch}.$ext',
        bytes: bytes.takeBytes(),
      );
      if (mounted && saved != null) error = '已导出';
    } catch (_) {
      error = preview ? '查看失败，请检查图片权限和有效期' : '导出失败，请检查权限、文件有效期和存储空间';
    } finally {
      exporting = false;
      remote.close(force: true);
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = rows(widget.detail['media'] ?? []);
    final task = object(widget.detail['task']);
    final caps = object(widget.detail['capabilities'] ?? {});
    final first = rows(task['results'] ?? []).firstOrNull;
    final source = media
        .where((m) => m['role'] == 'source' && m['media_type'] == 'audio')
        .firstOrNull;
    final pdf =
        task['pipeline'] == 'audio_asr_llm' &&
        caps['export_pdf_enabled'] == true &&
        (first?['asr'] as Map?)?['status'] == 'succeeded';
    final images = media
        .where((m) => m['role'] == 'source' && m['media_type'] == 'image')
        .toList();
    final now = DateTime.now();
    return Column(
      children: [
        if (source != null && !mediaAvailable(source, now))
          const Text('原声已过期或不可用'),
        if (images.isNotEmpty)
          RecognitionGallery(
            record: widget.path,
            images: images,
            canView: caps['view_media_enabled'] == true,
            canDownload: caps['download_media_enabled'] == true,
            busy: busy,
            transfer: (item, {preview = false, thumbnail}) =>
                transfer(item: item, preview: preview, thumbnail: thumbnail),
          ),
        Wrap(
          children: [
            for (final m in media)
              if (mediaAvailable(m, now) &&
                  (m['role'] == 'tts_audio' ||
                      (m == source && caps['playback_enabled'] == true)))
                TextButton(
                  onPressed: busy ? null : () => toggle(m),
                  child: Text(
                    playing == m['media_id'] && player?.playing == true
                        ? '暂停播放'
                        : m == source
                        ? '播放原声'
                        : '试听语音播报',
                  ),
                ),
            if (pdf)
              TextButton(
                onPressed: busy ? null : transfer,
                child: const Text('导出 PDF'),
              ),
            if (source != null &&
                mediaAvailable(source, now) &&
                caps['download_audio_enabled'] == true)
              TextButton(
                onPressed: busy ? null : () => transfer(item: source),
                child: const Text('导出原声'),
              ),
          ],
        ),
        if (playing != null && player != null)
          StreamBuilder<Duration>(
            stream: player!.positionStream,
            builder: (context, snapshot) {
              final duration = player!.duration?.inMilliseconds ?? 0;
              if (duration <= 0) return const SizedBox.shrink();
              return Slider(
                value: (snapshot.data?.inMilliseconds ?? 0)
                    .clamp(0, duration)
                    .toDouble(),
                max: duration.toDouble(),
                onChanged: (n) =>
                    player!.seek(Duration(milliseconds: n.round())),
              );
            },
          ),
        if (busy) const LinearProgressIndicator(),
        if (error != null) Text(error!),
        if (widget.transcript != null)
          widget.transcript!(
            !busy &&
                    source != null &&
                    caps['playback_enabled'] == true &&
                    mediaAvailable(source, now)
                ? (ms) {
                    if (mediaAvailable(source, DateTime.now())) {
                      unawaited(toggle(source, startMs: ms));
                    }
                  }
                : null,
          ),
      ],
    );
  }
}
