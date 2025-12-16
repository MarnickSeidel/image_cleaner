import 'dart:isolate';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// Isolate entry point for computing image scores
/// This runs in a separate isolate to avoid blocking the UI
@pragma('vm:entry-point')
void computeScoresIsolate(SendPort sendPort) async {
  final receivePort = ReceivePort();
  sendPort.send(receivePort.sendPort);

  await for (final message in receivePort) {
    if (message is Map<String, dynamic>) {
      final imageBytes = message['imageBytes'] as Uint8List;
      final width = message['width'] as int;
      final height = message['height'] as int;
      
      try {
        final image = img.decodeImage(imageBytes);
        if (image == null) {
          sendPort.send({
            'id': message['id'],
            'blurScore': 0.0,
            'resolutionScore': 0.0,
          });
          continue;
        }

        // Compute blur score
        final blurScore = _computeBlurScore(image);
        
        // Compute resolution score
        final resolutionScore = _computeResolutionScore(width, height);

        sendPort.send({
          'id': message['id'],
          'blurScore': blurScore,
          'resolutionScore': resolutionScore,
        });
      } catch (e) {
        debugPrint('Error in isolate: $e');
        sendPort.send({
          'id': message['id'],
          'blurScore': 0.0,
          'resolutionScore': 0.0,
        });
      }
    } else if (message == 'close') {
      break;
    }
  }
}

/// Compute blur score using Laplacian variance
double _computeBlurScore(img.Image image) {
  try {
    final gray = img.grayscale(image);
    final width = gray.width;
    final height = gray.height;
    final laplacian = <double>[];

    // Sample every 4th pixel for performance
    const step = 4;
    for (int y = step; y < height - step; y += step) {
      for (int x = step; x < width - step; x += step) {
        final centerPixel = gray.getPixel(x, y);
        final topPixel = gray.getPixel(x, y - step);
        final bottomPixel = gray.getPixel(x, y + step);
        final leftPixel = gray.getPixel(x - step, y);
        final rightPixel = gray.getPixel(x + step, y);

        final center = centerPixel.r.toDouble();
        final top = topPixel.r.toDouble();
        final bottom = bottomPixel.r.toDouble();
        final left = leftPixel.r.toDouble();
        final right = rightPixel.r.toDouble();

        final lapValue = (4 * center - (top + bottom + left + right)).abs();
        laplacian.add(lapValue);
      }
    }

    if (laplacian.isEmpty) return 0.0;

    final mean = laplacian.reduce((a, b) => a + b) / laplacian.length;
    final variance = laplacian
            .map((v) => (v - mean) * (v - mean))
            .reduce((a, b) => a + b) /
        laplacian.length;

    return variance;
  } catch (e) {
    return 0.0;
  }
}

/// Compute resolution score based on pixel count
double _computeResolutionScore(int width, int height) {
  final pixelCount = width * height;
  const maxPixels = 12_000_000; // 12MP
  return (pixelCount / maxPixels * 100).clamp(0.0, 100.0);
}

