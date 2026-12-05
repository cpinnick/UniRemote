import 'types.dart';

TvProvider makeProvider() => _Unavailable();

class _Unavailable implements TvProvider {
  @override
  Stream<TvEvent> get events => const Stream.empty();
  @override
  Future<void> disconnect() async {}
  @override
  Future<Television?> identify(String host) async => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => throw const TvFailure(
    'Local TV connections are available in the iPhone app. Explore the offline demo here.',
  );
}
