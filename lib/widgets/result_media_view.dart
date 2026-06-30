import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../models/prediction_result.dart';
import '../theme/app_theme.dart';
import 'network_video_player.dart';

/// Displays the annotated result: a cached network image, or a video player
/// when the API returns a video URL. The current API only returns images, but
/// both cases are handled gracefully.
class ResultMediaView extends StatelessWidget {
  const ResultMediaView({super.key, required this.result});

  final PredictionResult result;

  @override
  Widget build(BuildContext context) {
    switch (result.mediaType) {
      case ResultMediaType.video:
        return NetworkVideoPlayer(url: result.annotatedUrl!);
      case ResultMediaType.image:
        return CachedNetworkImage(
          imageUrl: result.annotatedUrl!,
          fit: BoxFit.cover,
          width: double.infinity,
          placeholder: (_, __) => const SizedBox(
            height: 220,
            child: Center(child: CircularProgressIndicator()),
          ),
          errorWidget: (_, __, ___) => const _MediaError(
            message: 'Could not load the annotated image.',
          ),
        );
      case ResultMediaType.none:
        return const _MediaError(message: 'No result media available.');
    }
  }
}

class _MediaError extends StatelessWidget {
  const _MediaError({required this.message});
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
          const Icon(Icons.broken_image_outlined, size: 40, color: Colors.grey),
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
