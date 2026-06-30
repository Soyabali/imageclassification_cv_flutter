/// A single class prediction returned by the API (used for both the top
/// prediction and each entry in the top-5 list).
class Prediction {
  const Prediction({required this.className, required this.confidence});

  final String className;
  final double confidence;

  factory Prediction.fromJson(Map<String, dynamic> json) {
    return Prediction(
      className: (json['class'] ?? '').toString(),
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0.0,
    );
  }

  /// Confidence formatted as a percentage string, e.g. `18.8%`.
  String get confidencePercent =>
      '${(confidence * 100).toStringAsFixed(1)}%';
}

/// The kind of media the API returned for the annotated result.
enum ResultMediaType { image, video, none }

/// Parsed response from `POST /predict/image`.
class PredictionResult {
  const PredictionResult({
    required this.filename,
    required this.prediction,
    required this.confidence,
    required this.top5,
    required this.annotatedUrl,
  });

  final String filename;
  final String prediction;
  final double confidence;
  final List<Prediction> top5;
  final String? annotatedUrl;

  String get confidencePercent => '${(confidence * 100).toStringAsFixed(1)}%';

  /// Inspects the annotated URL extension so the UI can decide between an
  /// image viewer and a video player. The current API only returns images,
  /// but this keeps the result widget future-proof.

  ResultMediaType get mediaType {
    final url = annotatedUrl;
    if (url == null || url.isEmpty) return ResultMediaType.none;
    final path = Uri.tryParse(url)?.path.toLowerCase() ?? url.toLowerCase();
    const videoExts = ['.mp4', '.mov', '.webm', '.avi', '.mkv', '.m4v'];
    if (videoExts.any(path.endsWith)) return ResultMediaType.video;
    return ResultMediaType.image;
  }

  factory PredictionResult.fromJson(Map<String, dynamic> json) {
    final rawTop5 = (json['top5_predictions'] as List<dynamic>?) ?? const [];
    return PredictionResult(
      filename: (json['filename'] ?? '').toString(),
      prediction: (json['prediction'] ?? '').toString(),
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0.0,
      top5: rawTop5
          .whereType<Map<String, dynamic>>()
          .map(Prediction.fromJson)
          .toList(),
      annotatedUrl: json['annotated_image_url']?.toString(),
    );
  }
}
