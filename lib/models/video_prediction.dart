import 'prediction_result.dart';

/// Events streamed by `POST /predict/video/stream` as Server-Sent Events.
///
/// The endpoint emits one `data: {...}` JSON object per line. Each object has
/// an `event` field which is one of: `start`, `frame`, `done`, `error`.
sealed class VideoStreamEvent {
  const VideoStreamEvent();

  /// Builds the right event subtype from a decoded SSE `data:` payload.
  ///
  /// [baseUrl] is used to normalize the final `annotated_video_url` so a URL
  /// pointing at the server's loopback address (e.g. `http://127.0.0.1:8000`)
  /// becomes reachable from a phone.
  factory VideoStreamEvent.fromJson(
    Map<String, dynamic> json, {
    required String baseUrl,
  }) {
    switch (json['event']) {
      case 'start':
        return VideoStartEvent.fromJson(json);
      case 'frame':
        return VideoFrameEvent.fromJson(json);
      case 'done':
        return VideoDoneEvent.fromJson(json, baseUrl: baseUrl);
      case 'error':
        return VideoErrorEvent(
          message: (json['message'] ?? 'The server reported an error.')
              .toString(),
        );
      default:
        return const VideoUnknownEvent();
    }
  }
}

/// `start` — fired once before any frames, carries the filename and the total
/// number of frames so the UI can show a determinate progress bar.
class VideoStartEvent extends VideoStreamEvent {
  const VideoStartEvent({required this.filename, required this.totalFrames});

  final String filename;
  final int totalFrames;

  factory VideoStartEvent.fromJson(Map<String, dynamic> json) {
    return VideoStartEvent(
      filename: (json['filename'] ?? '').toString(),
      totalFrames: (json['total_frames'] as num?)?.toInt() ?? 0,
    );
  }
}

/// `frame` — one per processed frame: the frame index, the top-1 prediction
/// and the full top-5 list.
class VideoFrameEvent extends VideoStreamEvent {
  const VideoFrameEvent({
    required this.frame,
    required this.className,
    required this.confidence,
    required this.top5,
  });

  final int frame;
  final String className;
  final double confidence;
  final List<Prediction> top5;

  String get confidencePercent => '${(confidence * 100).toStringAsFixed(1)}%';

  factory VideoFrameEvent.fromJson(Map<String, dynamic> json) {
    final rawTop5 = (json['top5'] as List<dynamic>?) ?? const [];
    return VideoFrameEvent(
      frame: (json['frame'] as num?)?.toInt() ?? 0,
      className: (json['class'] ?? '').toString(),
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0.0,
      top5: rawTop5
          .whereType<Map<String, dynamic>>()
          .map(Prediction.fromJson)
          .toList(),
    );
  }
}

/// `done` — fired last: the dominant class over the whole clip, the per-class
/// frame counts, and the URL of the playable annotated video.

class VideoDoneEvent extends VideoStreamEvent {
  const VideoDoneEvent({
    required this.totalFrames,
    required this.dominantClass,
    required this.classDistribution,
    required this.annotatedVideoUrl,
  });

  final int totalFrames;
  final String dominantClass;

  /// Class name -> number of frames classified as that class.
  final Map<String, int> classDistribution;
  /// Fully-qualified, device-reachable URL of the annotated `.mp4`.

  final String annotatedVideoUrl;

  /// Class distribution sorted from most to least frequent.
  List<MapEntry<String, int>> get sortedDistribution {
    final entries = classDistribution.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return entries;
  }

  factory VideoDoneEvent.fromJson(
    Map<String, dynamic> json, {
    required String baseUrl,
  }) {
    final rawDist = (json['class_distribution'] as Map<String, dynamic>?) ??
        const <String, dynamic>{};
    return VideoDoneEvent(
      totalFrames: (json['total_frames'] as num?)?.toInt() ?? 0,
      dominantClass: (json['dominant_class'] ?? '').toString(),
      classDistribution: rawDist.map(
        (key, value) => MapEntry(key, (value as num?)?.toInt() ?? 0),
      ),
      annotatedVideoUrl: normalizeMediaUrl(
        (json['annotated_video_url'] ?? '').toString(),
        baseUrl,
      ),
    );
  }
}

/// `error` — the server failed mid-stream; [message] is safe to show.
class VideoErrorEvent extends VideoStreamEvent {
  const VideoErrorEvent({required this.message});
  final String message;
}

/// Any event type we don't recognise — ignored by the UI.
class VideoUnknownEvent extends VideoStreamEvent {
  const VideoUnknownEvent();
}

/// Rewrites a media URL that points at the server's loopback/localhost address
/// onto [baseUrl]'s host so it is reachable from a phone or emulator.
///
/// URLs that already use a real host are returned unchanged.
String normalizeMediaUrl(String raw, String baseUrl) {
  if (raw.isEmpty) return raw;
  final uri = Uri.tryParse(raw);
  if (uri == null) return raw;

  const loopbackHosts = {'localhost', '127.0.0.1', '0.0.0.0', '10.0.2.2', ''};
  if (!loopbackHosts.contains(uri.host)) return raw;

  final base = Uri.parse(baseUrl);
  return base
      .replace(
        path: uri.path,
        query: uri.hasQuery ? uri.query : null,
      )
      .toString();
}
