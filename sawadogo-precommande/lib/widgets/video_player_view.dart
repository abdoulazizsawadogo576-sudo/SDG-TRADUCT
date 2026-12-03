import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';

import '../models/media_item.dart';
import '../providers/app_services.dart';

/// Lecteur vidéo : fichier local ou URL Firebase Storage.
class VideoPlayerView extends StatefulWidget {
  final MediaItem video;
  const VideoPlayerView({super.key, required this.video});

  @override
  State<VideoPlayerView> createState() => _VideoPlayerViewState();
}

class _VideoPlayerViewState extends State<VideoPlayerView> {
  VideoPlayerController? _c;
  String? _error;
  bool _started = false;

  Future<void> _start() async {
    setState(() => _started = true);
    final file = context.read<AppServices>().media.localFile(widget.video);
    final c = file != null
        ? VideoPlayerController.file(file)
        : widget.video.remoteUrl != null
            ? VideoPlayerController.networkUrl(
                Uri.parse(widget.video.remoteUrl!))
            : null;
    if (c == null) {
      setState(() => _error = 'Vidéo indisponible.');
      return;
    }
    _c = c;
    try {
      await c.initialize();
      c.addListener(_onTick);
      await c.play();
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) {
        setState(() => _error =
            'Lecture impossible. Vérifiez votre connexion Internet.');
      }
    }
  }

  void _onTick() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _c?.removeListener(_onTick);
    _c?.dispose();
    super.dispose();
  }

  String _fmt(Duration d) =>
      '${d.inMinutes.remainder(60).toString().padLeft(2, '0')}:'
      '${d.inSeconds.remainder(60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final c = _c;
    Widget child;
    if (_error != null) {
      child = Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(_error!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70)),
        ),
      );
    } else if (!_started) {
      child = InkWell(
        onTap: _start,
        child: const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.play_circle_fill_rounded,
                  size: 64, color: Colors.white),
              SizedBox(height: 8),
              Text('Lire la vidéo', style: TextStyle(color: Colors.white)),
            ],
          ),
        ),
      );
    } else if (c == null || !c.value.isInitialized) {
      child = const Center(
          child: CircularProgressIndicator(color: Colors.white));
    } else {
      child = Stack(
        alignment: Alignment.center,
        children: [
          Center(
            child: AspectRatio(
              aspectRatio: c.value.aspectRatio,
              child: VideoPlayer(c),
            ),
          ),
          Positioned.fill(
            child: GestureDetector(
              onTap: () => c.value.isPlaying ? c.pause() : c.play(),
              child: AnimatedOpacity(
                opacity: c.value.isPlaying ? 0 : 1,
                duration: const Duration(milliseconds: 200),
                child: Container(
                  color: Colors.black26,
                  child: const Icon(Icons.play_arrow_rounded,
                      size: 64, color: Colors.white),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
              color: Colors.black45,
              child: Row(
                children: [
                  Text(_fmt(c.value.position),
                      style:
                          const TextStyle(color: Colors.white, fontSize: 12)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: VideoProgressIndicator(
                      c,
                      allowScrubbing: true,
                      colors: VideoProgressColors(
                        playedColor: Theme.of(context).colorScheme.secondary,
                        bufferedColor: Colors.white38,
                        backgroundColor: Colors.white12,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(_fmt(c.value.duration),
                      style:
                          const TextStyle(color: Colors.white, fontSize: 12)),
                  IconButton(
                    tooltip: c.value.volume == 0 ? 'Activer le son' : 'Couper le son',
                    onPressed: () => c.setVolume(c.value.volume == 0 ? 1 : 0),
                    icon: Icon(
                      c.value.volume == 0
                          ? Icons.volume_off_rounded
                          : Icons.volume_up_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Container(
        color: Colors.black,
        height: 240,
        width: double.infinity,
        child: child,
      ),
    );
  }
}
