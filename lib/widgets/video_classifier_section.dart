import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/video_prediction.dart';
import '../services/classification_service.dart';
import '../theme/app_theme.dart';
import 'network_video_player.dart';

/// The Video tab: pick a clip, stream live frame-by-frame predictions from
/// `POST /predict/video/stream`, then play the annotated result video.
class VideoClassifierSection extends StatefulWidget {
  const VideoClassifierSection({super.key, required this.service});

  final ClassificationService service;

  @override
  State<VideoClassifierSection> createState() => _VideoClassifierSectionState();
}

class _VideoClassifierSectionState extends State<VideoClassifierSection> {
  final ImagePicker _picker = ImagePicker();

  File? _selectedVideo;
  StreamSubscription<VideoStreamEvent>? _subscription;

  bool _streaming = false;
  String? _error;

  // Live stream state.
  VideoStartEvent? _start;
  VideoFrameEvent? _currentFrame;
  VideoDoneEvent? _done;

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  Future<void> _pickVideo(ImageSource source) async {
    try {
      final picked = await _picker.pickVideo(
        source: source,
        maxDuration: const Duration(minutes: 2),
      );
      if (picked == null) return; // User cancelled.
      await _subscription?.cancel();
      setState(() {
        _selectedVideo = File(picked.path);
        _streaming = false;
        _error = null;
        _start = null;
        _currentFrame = null;
        _done = null;
      });
    } catch (_) {
      _showSnack(
        source == ImageSource.camera
            ? 'Could not open the camera. Please check app permissions.'
            : 'Could not open the gallery. Please check app permissions.',
      );
    }
  }

  void _analyze() {
    final video = _selectedVideo;
    if (video == null) {
      _showSnack('Please select or record a video first.');
      return;
    }

    setState(() {
      _streaming = true;
      _error = null;
      _start = null;
      _currentFrame = null;
      _done = null;
    });

    _subscription?.cancel();
    _subscription = widget.service.predictVideoStream(video).listen(
      (event) {
        if (!mounted) return;
        switch (event) {
          case VideoStartEvent():
            setState(() => _start = event);
          case VideoFrameEvent():
            setState(() => _currentFrame = event);
          case VideoDoneEvent():
            setState(() {
              _done = event;
              _streaming = false;
            });
          case VideoErrorEvent():
            setState(() {
              _error = event.message;
              _streaming = false;
            });
          case VideoUnknownEvent():
            break;
        }
      },
      onError: (Object e) {
        if (!mounted) return;
        setState(() {
          _error = e is ClassificationException
              ? e.message
              : 'Something went wrong while analyzing the video.';
          _streaming = false;
        });
      },
      onDone: () {
        if (!mounted) return;
        if (_streaming) setState(() => _streaming = false);
      },
    );
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildInputCard(),
              const SizedBox(height: 20),
              _buildResultSection(),
            ],
          ),
        ),
      ),
    );
  }

  // ---- Input card: video preview + gallery / record / analyze buttons ----
  Widget _buildInputCard() {
    final fileName = _selectedVideo?.path.split(Platform.pathSeparator).last;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: _selectedVideo == null
                    ? const _VideoPlaceholder()
                    : _SelectedVideoBanner(fileName: fileName ?? 'video'),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _streaming
                        ? null
                        : () => _pickVideo(ImageSource.camera),
                    icon: const Icon(Icons.videocam_rounded, size: 20),
                    label: const Text('Record'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: AppTheme.primary,
                      side: const BorderSide(color: AppTheme.primary),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _streaming
                        ? null
                        : () => _pickVideo(ImageSource.gallery),
                    icon: const Icon(Icons.video_library_rounded, size: 20),
                    label: const Text('Gallery'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: AppTheme.primary,
                      side: const BorderSide(color: AppTheme.primary),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ElevatedButton.icon(
              onPressed:
                  (_streaming || _selectedVideo == null) ? null : _analyze,
              icon: _streaming
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation(Colors.white),
                      ),
                    )
                  : const Icon(Icons.auto_awesome, size: 20),
              label: Text(_streaming ? 'Analyzing…' : 'Analyze video'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---- Result section: error, live frames, or the final summary ----
  Widget _buildResultSection() {
    if (_error != null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              const Icon(Icons.cloud_off_rounded,
                  size: 44, color: Colors.redAccent),
              const SizedBox(height: 12),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: _analyze,
                icon: const Icon(Icons.refresh),
                label: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
    }

    // Final result takes priority once the stream is done.
    final done = _done;
    if (done != null) return _DoneResultCard(done: done);

    if (_streaming) return _LiveFrameCard(start: _start, frame: _currentFrame);

    return const SizedBox.shrink();
  }
}

// ---------------------------------------------------------------------------
// Live, frame-by-frame view shown while the stream is in progress.
// ---------------------------------------------------------------------------
class _LiveFrameCard extends StatelessWidget {
  const _LiveFrameCard({required this.start, required this.frame});

  final VideoStartEvent? start;
  final VideoFrameEvent? frame;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = start?.totalFrames ?? 0;
    final current = frame?.frame ?? 0;
    final progress = (total > 0) ? (current / total).clamp(0.0, 1.0) : null;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.sensors, color: AppTheme.primary, size: 20),
                const SizedBox(width: 8),
                Text(
                  'Live predictions',
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                Text(
                  total > 0 ? 'Frame $current / $total' : 'Frame $current',
                  style: theme.textTheme.bodySmall?.copyWith(color: Colors.grey),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 8,
                backgroundColor: AppTheme.primary.withValues(alpha: 0.12),
                valueColor: const AlwaysStoppedAnimation(AppTheme.primary),
              ),
            ),
            const SizedBox(height: 20),
            if (frame == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Text(
                    'Waiting for the first frame…',
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
              )
            else ...[
              _HeadlinePrediction(
                label: frame!.className,
                confidencePercent: frame!.confidencePercent,
              ),
              const SizedBox(height: 20),
              Text(
                'Top 5 this frame',
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              ...frame!.top5.asMap().entries.map(
                    (e) => _ConfidenceBar(
                      label: e.value.className,
                      trailing: e.value.confidencePercent,
                      value: e.value.confidence,
                      highlight: e.key == 0,
                    ),
                  ),
            ],
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Final summary: annotated video player + dominant class + distribution.
// ---------------------------------------------------------------------------
class _DoneResultCard extends StatelessWidget {
  const _DoneResultCard({required this.done});

  final VideoDoneEvent done;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = done.totalFrames > 0
        ? done.totalFrames
        : done.classDistribution.values.fold<int>(0, (a, b) => a + b);

    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (done.annotatedVideoUrl.isNotEmpty)
            NetworkVideoPlayer(url: done.annotatedVideoUrl, autoPlay: false),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _HeadlinePrediction(
                  label: done.dominantClass,
                  subtitle: 'Dominant class · $total frames analyzed',
                ),
                const SizedBox(height: 20),
                Text(
                  'Class distribution',
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                ...() {
                  final entries = done.sortedDistribution;
                  return entries.asMap().entries.map((e) {
                    final frames = e.value.value;
                    final fraction = total > 0 ? frames / total : 0.0;
                    return _ConfidenceBar(
                      label: e.value.key,
                      trailing:
                          '$frames (${(fraction * 100).toStringAsFixed(0)}%)',
                      value: fraction,
                      highlight: e.key == 0,
                    );
                  });
                }(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Small shared pieces.
// ---------------------------------------------------------------------------
class _HeadlinePrediction extends StatelessWidget {
  const _HeadlinePrediction({
    required this.label,
    this.confidencePercent,
    this.subtitle,
  });

  final String label;
  final String? confidencePercent;
  final String? subtitle;

  String _pretty(String raw) =>
      raw.isEmpty ? '—' : raw[0].toUpperCase() + raw.substring(1);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          colors: [AppTheme.primary, AppTheme.secondary],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'PREDICTION',
            style: theme.textTheme.labelSmall
                ?.copyWith(color: Colors.white70, letterSpacing: 1.5),
          ),
          const SizedBox(height: 4),
          Text(
            _pretty(label),
            style: theme.textTheme.headlineSmall
                ?.copyWith(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          if (confidencePercent != null) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(Icons.verified, color: Colors.white, size: 18),
                const SizedBox(width: 6),
                Text(
                  '$confidencePercent confidence',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(
              subtitle!,
              style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white),
            ),
          ],
        ],
      ),
    );
  }
}

class _ConfidenceBar extends StatelessWidget {
  const _ConfidenceBar({
    required this.label,
    required this.trailing,
    required this.value,
    required this.highlight,
  });

  final String label;
  final String trailing;
  final double value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = highlight ? AppTheme.primary : AppTheme.secondary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: highlight ? FontWeight.bold : FontWeight.w500,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                trailing,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(fontWeight: FontWeight.bold, color: color),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: value.clamp(0.0, 1.0)),
              duration: const Duration(milliseconds: 400),
              curve: Curves.easeOutCubic,
              builder: (context, v, _) => LinearProgressIndicator(
                value: v,
                minHeight: 8,
                backgroundColor: color.withValues(alpha: 0.12),
                valueColor: AlwaysStoppedAnimation(color),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SelectedVideoBanner extends StatelessWidget {
  const _SelectedVideoBanner({required this.fileName});
  final String fileName;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppTheme.primary.withValues(alpha: 0.06),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.movie_creation_rounded,
              size: 48, color: AppTheme.primary),
          const SizedBox(height: 12),
          Text(
            fileName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          const Text(
            'Ready to analyze',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ],
      ),
    );
  }
}

class _VideoPlaceholder extends StatelessWidget {
  const _VideoPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppTheme.primary.withValues(alpha: 0.06),
      alignment: Alignment.center,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.video_call_outlined,
              size: 48, color: AppTheme.primary.withValues(alpha: 0.5)),
          const SizedBox(height: 12),
          Text(
            'No video selected',
            style: TextStyle(color: AppTheme.primary.withValues(alpha: 0.7)),
          ),
          const SizedBox(height: 4),
          const Text(
            'Use Record or Gallery to choose one',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ],
      ),
    );
  }
}
