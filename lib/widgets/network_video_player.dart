import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../theme/app_theme.dart';

/// A self-contained network video player with a play/pause overlay, a
/// scrubbable progress bar and a replay button when playback finishes.
///
/// Used for the annotated result video on both Android and iOS. Handles the
/// load → ready → error states gracefully so a bad URL never crashes the UI.
class NetworkVideoPlayer extends StatefulWidget {
  const NetworkVideoPlayer({
    super.key,
    required this.url,
    this.autoPlay = false,
  });

  final String url;
  final bool autoPlay;

  @override
  State<NetworkVideoPlayer> createState() => _NetworkVideoPlayerState();
}

class _NetworkVideoPlayerState extends State<NetworkVideoPlayer> {
  late VideoPlayerController _controller;
  bool _ready = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _initController();
  }

  void _initController() {
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.url))
      ..addListener(_onTick)
      ..initialize().then((_) {
        if (!mounted) return;
        setState(() => _ready = true);
        if (widget.autoPlay) _controller.play();
      }).catchError((_) {
        if (!mounted) return;
        setState(() => _failed = true);
      });
  }
  // Rebuild on play/pause/position changes so the overlay icon stays in sync.
  void _onTick() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant NetworkVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Swap the source if the URL changes (e.g. a new video is analyzed).
    if (oldWidget.url != widget.url) {
      _controller
        ..removeListener(_onTick)
        ..dispose();
      _ready = false;
      _failed = false;
      _initController();
    }
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_onTick)
      ..dispose();
    super.dispose();
  }

  void _togglePlay() {
    final value = _controller.value;
    final ended = value.position >= value.duration && value.duration > Duration.zero;
    if (ended) {
      _controller
        ..seekTo(Duration.zero)
        ..play();
    } else if (value.isPlaying) {
      _controller.pause();
    } else {
      _controller.play();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return const _PlayerMessage(
        icon: Icons.videocam_off_outlined,
        message: 'Could not load the annotated video.',
      );
    }
    if (!_ready) {
      return const SizedBox(
        height: 220,
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final value = _controller.value;
    final ended =
        value.position >= value.duration && value.duration > Duration.zero;
    final aspect = value.aspectRatio == 0 ? 16 / 9 : value.aspectRatio;

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: AspectRatio(
        aspectRatio: aspect,
        child: GestureDetector(
          onTap: _togglePlay,
          child: Stack(
            alignment: Alignment.center,
            children: [
              VideoPlayer(_controller),
              // Dim slightly when paused so the control is clearly visible.
              if (!value.isPlaying)
                Container(color: Colors.black.withValues(alpha: 0.18)),
              if (!value.isPlaying)
                Icon(
                  ended ? Icons.replay_circle_filled : Icons.play_circle_fill,
                  size: 64,
                  color: Colors.white.withValues(alpha: 0.95),
                ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _PositionLabel(controller: _controller),
                    VideoProgressIndicator(
                      _controller,
                      allowScrubbing: true,
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      colors: VideoProgressColors(
                        playedColor: AppTheme.primary,
                        bufferedColor: Colors.white54,
                        backgroundColor: Colors.white24,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PositionLabel extends StatelessWidget {
  const _PositionLabel({required this.controller});
  final VideoPlayerController controller;

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final value = controller.value;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [Colors.black54, Colors.transparent],
        ),
      ),
      child: Text(
        '${_fmt(value.position)} / ${_fmt(value.duration)}',
        style: const TextStyle(color: Colors.white, fontSize: 12),
      ),
    );
  }
}

class _PlayerMessage extends StatelessWidget {
  const _PlayerMessage({required this.icon, required this.message});
  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 200,
      color: AppTheme.primary.withValues(alpha: 0.06),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 40, color: Colors.grey),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.grey),
          ),
        ],
      ),
    );
  }
}
