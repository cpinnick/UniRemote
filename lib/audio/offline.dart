import 'network.dart';
import 'protocol.dart';
import '../engine/types.dart';

AudioNetwork makeAudioNetwork() => _UnavailableAudio();

class _UnavailableAudio implements AudioNetwork {
  @override
  Future<PairCandidate> probe(String host, {String? pin}) async =>
      throw const TvFailure('Wi-Fi audio requires the iPhone app.');
  @override
  AudioDevice open(PairCandidate target, {bool Function()? current}) =>
      throw const TvFailure(
        'Select the offline demo to preview audio controls.',
      );
}
