import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import '../models/prediction_result.dart';
import '../models/video_prediction.dart';

/// Friendly, throwable error with a message safe to show the user directly.
class ClassificationException implements Exception {

  ClassificationException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Talks to the weather image-classification REST API hosted on Render.
class ClassificationService {
  ClassificationService({http.Client? client})
      : _client = client ?? http.Client();

  // Local dev server on the LAN. The phone must be on the same Wi-Fi as the
  // machine running `uvicorn ... --host 0.0.0.0 --port 8000`. Swap back to the
  // Render URL once the streaming endpoint is deployed there.
  static const String baseUrl = 'http://192.168.0.134:8000';
  final http.Client _client;

  /// Logs API traffic to the console (DEBUG builds only) so you can see exactly
  /// what is sent to and received from the API. Shows up in `flutter run`,
  /// `flutter logs`, the IDE Debug Console, and Xcode/Android Studio logs.

  void _log(String message) {
    if (kDebugMode) developer.log(message, name: 'API');
  }

  /// Uploads [imageFile] to `POST /predict/image` and parses the response.
  ///
  /// Throws a [ClassificationException] with a user-friendly message on any
  /// failure (no connection, timeout, bad status, malformed body).

  Future<PredictionResult> predictImage(File imageFile) async {
    final uri = Uri.parse('$baseUrl/predict/image');

    try {
      final contentType = _contentTypeFor(imageFile.path);
      final request = http.MultipartRequest('POST', uri)
        ..headers['accept'] = 'application/json'
        ..files.add(await http.MultipartFile.fromPath(
          'file',
          imageFile.path,
          contentType: contentType,
        ));

      _log('➡️  SEND  POST $uri\n'
          '    headers: ${request.headers}\n'
          '    file: "${imageFile.path}" ($contentType)');

      // Render's free tier can cold-start for ~30-60s, so allow a long window.
      final streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 90));
      final response = await http.Response.fromStream(streamed);

      _log('⬅️  RECV  ${response.statusCode} from $uri\n'
          '    body: ${response.body}');

      if (response.statusCode != 200) {
        throw ClassificationException(
          'The server returned an error (${response.statusCode}). '
          'Please try again in a moment.',
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw ClassificationException('Unexpected response from the server.');
      }
      return PredictionResult.fromJson(decoded);
    } on ClassificationException {
      rethrow;
    } on SocketException {
      throw ClassificationException(
        'No internet connection. Please check your network and try again.',
      );
    } on TimeoutException {
      throw ClassificationException(
        'The request timed out. The server may be waking up — please try again.',
      );
    } on FormatException {
      throw ClassificationException('Could not read the server response.');
    } catch (_) {
      throw ClassificationException(
        'Something went wrong while classifying the image. Please try again.',
      );
    }
  }

  /// Uploads [videoFile] to `POST /predict/video/stream` and yields each
  /// Server-Sent Event as it arrives: a [VideoStartEvent], then one
  /// [VideoFrameEvent] per processed frame, and finally a [VideoDoneEvent]
  /// carrying the playable `annotated_video_url`.
  ///
  /// Connection-level problems (no network, timeout, bad status) are surfaced
  /// as a [ClassificationException] on the stream's error channel. A server
  /// failure mid-stream arrives as a [VideoErrorEvent] data value instead.
  Stream<VideoStreamEvent> predictVideoStream(File videoFile) async* {
    final uri = Uri.parse('$baseUrl/predict/video/stream');

    final contentType = _videoContentTypeFor(videoFile.path);
    final request = http.MultipartRequest('POST', uri)
      ..headers['accept'] = 'text/event-stream'
      ..files.add(await http.MultipartFile.fromPath(
        'file',
        videoFile.path,
        contentType: contentType,
      ));

    _log('➡️  SEND  POST $uri\n'
        '    headers: ${request.headers}\n'
        '    file: "${videoFile.path}" ($contentType)');

    final http.StreamedResponse streamed;
    try {
      // Long window: Render's free tier can cold-start before streaming begins.
      streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 120));
    } on SocketException {
      throw ClassificationException(
        'No internet connection. Please check your network and try again.',
      );
    } on TimeoutException {
      throw ClassificationException(
        'The request timed out. The server may be waking up — please try again.',
      );
    } catch (_) {
      throw ClassificationException(
        'Could not reach the server. Please try again.',
      );
    }

    _log('⬅️  RECV  ${streamed.statusCode} from $uri '
        '(content-type: ${streamed.headers['content-type']})');

    if (streamed.statusCode != 200) {
      throw ClassificationException(
        'The server returned an error (${streamed.statusCode}). '
        'Please try again in a moment.',
      );
    }

    // SSE frames are newline-delimited `data: {...}` lines separated by blank
    // lines. Decode incrementally and parse each data line as it arrives.
    final lines =
        streamed.stream.transform(utf8.decoder).transform(const LineSplitter());

    await for (final line in lines) {
      final trimmed = line.trim();
      if (!trimmed.startsWith('data:')) continue;

      final payload = trimmed.substring(5).trim();
      if (payload.isEmpty) continue;

      _log('📡 STREAM  $payload');

      final Object? decoded;
      try {
        decoded = jsonDecode(payload);
      } on FormatException {
        continue; // Skip a partial/garbled line rather than aborting.
      }
      if (decoded is! Map<String, dynamic>) continue;

      yield VideoStreamEvent.fromJson(decoded, baseUrl: baseUrl);
    }
  }

  /// Best-effort content type from the file extension.
  MediaType _contentTypeFor(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.png')) return MediaType('image', 'png');
    if (lower.endsWith('.webp')) return MediaType('image', 'webp');
    if (lower.endsWith('.heic')) return MediaType('image', 'heic');
    return MediaType('image', 'jpeg');
  }

  /// Best-effort video content type from the file extension.
  MediaType _videoContentTypeFor(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.avi')) return MediaType('video', 'x-msvideo');
    if (lower.endsWith('.mov')) return MediaType('video', 'quicktime');
    if (lower.endsWith('.mkv')) return MediaType('video', 'x-matroska');
    if (lower.endsWith('.webm')) return MediaType('video', 'webm');
    return MediaType('video', 'mp4');
  }

  void dispose() => _client.close();
}
