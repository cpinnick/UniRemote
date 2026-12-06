import '../engine/types.dart';
import 'protocol.dart';
export 'offline.dart'
    if (dart.library.io) '../engine/vizio.dart'
    show makeAudioNetwork;

abstract interface class AudioNetwork {
  Future<PairCandidate> probe(String host, {String? pin});
  AudioDevice open(PairCandidate target, {bool Function()? current});
}
