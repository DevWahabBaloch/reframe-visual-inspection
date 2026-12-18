import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:cryptography/cryptography.dart';

/// SHA-256 of a file, as lowercase hex. Streams, so large photos are fine.
Future<String> hashFile(File file) async =>
    (await crypto.sha256.bind(file.openRead()).first).toString();

String hashBytes(List<int> bytes) => crypto.sha256.convert(bytes).toString();

/// Holds the device's signing key between runs.
abstract class KeyStore {
  Future<String?> read();
  Future<void> write(String value);
}

class MemoryKeyStore implements KeyStore {
  String? _value;
  @override
  Future<String?> read() async => _value;
  @override
  Future<void> write(String value) async => _value = value;
}

class SignedManifest {
  const SignedManifest({
    required this.signature,
    required this.publicKey,
    required this.sha256,
  });

  /// Base64 Ed25519 signature over the manifest bytes.
  final String signature;

  /// Base64 public key of the device that signed.
  final String publicKey;

  /// Hash of the manifest bytes.
  final String sha256;

  /// Short form for people to compare, such as in a report footer.
  String get fingerprint => hashBytes(base64Decode(publicKey)).substring(0, 16);
}

/// Signs inspection manifests with a key that is created on first use and
/// never leaves the device. A signature shows the manifest has not changed
/// since this device signed it. It does not prove the device clock was right.
class EvidenceSigner {
  EvidenceSigner(this._keys);

  final KeyStore _keys;
  static final _algorithm = Ed25519();
  SimpleKeyPair? _pair;

  Future<SimpleKeyPair> _keyPair() async {
    if (_pair != null) return _pair!;
    final stored = await _keys.read();
    if (stored != null) {
      return _pair = await _algorithm.newKeyPairFromSeed(base64Decode(stored));
    }
    final pair = await _algorithm.newKeyPair();
    await _keys.write(base64Encode(await pair.extractPrivateKeyBytes()));
    return _pair = pair;
  }

  Future<String> publicKey() async =>
      base64Encode((await (await _keyPair()).extractPublicKey()).bytes);

  Future<SignedManifest> sign(Uint8List manifest) async {
    final pair = await _keyPair();
    final signature = await _algorithm.sign(manifest, keyPair: pair);
    return SignedManifest(
      signature: base64Encode(signature.bytes),
      publicKey: base64Encode((signature.publicKey as SimplePublicKey).bytes),
      sha256: hashBytes(manifest),
    );
  }

  /// True only if [signature] was made over exactly [manifest] by [publicKey].
  static Future<bool> verify(
    Uint8List manifest,
    String signature,
    String publicKey,
  ) async {
    try {
      return await _algorithm.verify(
        manifest,
        signature: Signature(
          base64Decode(signature),
          publicKey: SimplePublicKey(
            base64Decode(publicKey),
            type: KeyPairType.ed25519,
          ),
        ),
      );
    } catch (_) {
      return false;
    }
  }
}

/// Stable JSON: keys sorted at every level, so the same content always gives
/// the same bytes.
Uint8List canonicalJson(Object? value) =>
    Uint8List.fromList(utf8.encode(jsonEncode(_sorted(value))));

Object? _sorted(Object? v) {
  if (v is Map) {
    return {
      for (final k in (v.keys.toList()..sort())) k as String: _sorted(v[k]),
    };
  }
  if (v is List) return [for (final e in v) _sorted(e)];
  return v;
}
