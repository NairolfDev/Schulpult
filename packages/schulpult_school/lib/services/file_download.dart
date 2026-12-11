import 'dart:async';
import 'dart:io';

/// The user stopped a download.
class DownloadCancelled implements Exception {
  const DownloadCancelled();
}

/// Streams [body] into [file] through `<file>.part`, renamed (replacing an
/// older file) only once complete, so a failure never leaves half a file.
/// [onProgress] gets the bytes so far and [total] (0 if unknown);
/// [cancelled] is asked after every chunk; a stall longer than [idle] fails
/// with a [TimeoutException].
// ponytail: cancel is noticed with the next chunk; a stalled stream needs
// [idle] to end.
Future<void> pipeToFile(
  Stream<List<int>> body,
  File file, {
  int total = 0,
  void Function(int received, int total)? onProgress,
  bool Function()? cancelled,
  Duration idle = const Duration(seconds: 30),
}) async {
  final part = File('${file.path}.part');
  await part.parent.create(recursive: true);
  final sink = part.openWrite();
  var received = 0;
  try {
    await for (final chunk in body.timeout(idle)) {
      if (cancelled?.call() ?? false) throw const DownloadCancelled();
      sink.add(chunk);
      received += chunk.length;
      onProgress?.call(received, total);
    }
    await sink.close();
  } catch (_) {
    try {
      await sink.close();
    } catch (_) {}
    if (await part.exists()) await part.delete();
    rethrow;
  }
  await part.rename(file.path);
}
