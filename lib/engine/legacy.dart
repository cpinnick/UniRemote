import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../branding.dart';
import 'types.dart';

List<int> _field(List<int> data) => [
  data.length & 255,
  data.length >> 8,
  ...data,
];
List<int> _label(String value) =>
    _field(ascii.encode(base64Encode(utf8.encode(value))));
List<int> _frame(List<int> payload) => [0, 0, 0, ..._field(payload)];

Stream<List<int>> _frames(Socket socket) async* {
  final buffer = <int>[];
  await for (final chunk in socket) {
    buffer.addAll(chunk);
    while (buffer.length >= 5) {
      final offset = 3 + buffer[1] + (buffer[2] << 8);
      if (offset > 1027) throw const TvFailure('Invalid classic TV identity.');
      if (buffer.length < offset + 2) break;
      final end = offset + 2 + buffer[offset] + (buffer[offset + 1] << 8);
      if (end > 8192) throw const TvFailure('Invalid classic TV response.');
      if (buffer.length < end) break;
      yield buffer.sublist(offset + 2, end);
      buffer.removeRange(0, end);
    }
  }
}

class ClassicSession {
  ClassicSession(this.socket, this.onLost);
  final Socket socket;
  final void Function() onLost;
  final _grant = Completer<void>();
  Completer<void>? _ack;
  bool _closed = false;
  Future<void> _queue = Future.value();

  Future<void> authorize(Duration timeout) async {
    _frames(socket).listen(
      (body) {
        if (body.length == 4 &&
            body[0] == 100 &&
            body[1] == 0 &&
            body[2] == 1 &&
            body[3] == 0) {
          if (!_grant.isCompleted) _grant.complete();
        } else if (body.isNotEmpty && body.first == 10 && !_grant.isCompleted) {
          return; // The TV is displaying its authorization prompt.
        } else if (body.length == 4 &&
            body.every((v) => v == 0) &&
            _grant.isCompleted) {
          final ack = _ack;
          if (ack != null && !ack.isCompleted) ack.complete();
        } else {
          _finish(
            const TvFailure('The classic TV denied or rejected this request.'),
          );
        }
      },
      onDone: () => _finish(
        const TvFailure('The classic TV disconnected.', retryable: true),
      ),
      onError: (Object e) => _finish(
        const TvFailure('The classic connection was lost.', retryable: true),
      ),
      cancelOnError: true,
    );
    socket.add(
      _frame([
        100,
        0,
        ..._label(socket.address.address),
        ..._label(
          'UniRemote',
        ), // Stable classic client ID used by existing TV approvals.
        ..._label(appDisplayName),
      ]),
    );
    await _grant.future.timeout(
      timeout,
      onTimeout: () => throw const TvFailure('TV approval timed out.'),
    );
  }

  Future<void> key(RemoteKey key) {
    final next = _queue.then((_) async {
      if (_closed) throw const TvFailure('The TV is disconnected.');
      final ack = _ack = Completer<void>();
      socket.add(_frame([0, 0, 0, ..._label(key.wire)]));
      try {
        await ack.future.timeout(
          const Duration(seconds: 3),
          onTimeout: () {
            close();
            throw const TvFailure(
              'The classic TV did not acknowledge the key.',
            );
          },
        );
      } finally {
        _ack = null;
      }
    });
    _queue = next.catchError((Object _) {});
    return next;
  }

  void _finish(TvFailure reason) {
    if (_closed) return;
    _closed = true;
    if (!_grant.isCompleted) _grant.completeError(reason);
    final ack = _ack;
    if (ack != null && !ack.isCompleted) ack.completeError(reason);
    socket.destroy();
    onLost();
  }

  void close() => _finish(const TvFailure('The classic session closed.'));
}
