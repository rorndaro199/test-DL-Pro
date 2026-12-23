import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class LicenseState {
  const LicenseState({
    required this.isLoggedIn,
    this.email,
    this.machineCode,
    this.status = 'none',
    this.expiresAt,
    this.denialCode,
    this.denialMessage,
    this.isOffline = true,
  });

  factory LicenseState.unauthenticated([String? code, String? message, String? machineCode]) {
    return LicenseState(
      isLoggedIn: false,
      machineCode: machineCode,
      status: 'unauthenticated',
      denialCode: code,
      denialMessage: message,
      isOffline: true,
    );
  }

  factory LicenseState.active({
    required String email,
    required String machineCode,
    required DateTime expiresAt,
    bool isOffline = true,
  }) {
    return LicenseState(
      isLoggedIn: true,
      email: email,
      machineCode: machineCode,
      status: 'active',
      expiresAt: expiresAt,
      isOffline: isOffline,
    );
  }

  final bool isLoggedIn;
  final String? email;
  final String? machineCode;
  final String status;
  final DateTime? expiresAt;
  final String? denialCode;
  final String? denialMessage;
  final bool isOffline;

  int get remainingDays {
    if (expiresAt == null) return 0;
    final diff = expiresAt!.difference(DateTime.now());
    return diff.inDays.clamp(0, 999999);
  }
}

class LicenseActivationResult {
  const LicenseActivationResult({
    required this.ok,
    this.errorMessage,
    this.code,
  });

  final bool ok;
  final String? errorMessage;
  final String? code;
}

class LicenseService with ChangeNotifier {
  static final LicenseService instance = LicenseService._internal();
  LicenseService._internal();

  // Kept for HongguoService bridge compatibility
  static const String serverUrl = 'https://license-dub-pro.onrender.com';
  static const String productId = 'app_download_apk';
  static const String productName = 'App Download APK';
  static const String contactUrl = 'https://t.me/rorn_daro';

  static const _storageChannel = MethodChannel('com.trabekprey.downloader/storage');
  static const String _machineAlphabet = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ';
  static const int _clockRollbackToleranceSeconds = 5 * 60;
  static const int _minReasonableUnixTime = 1577836800; // 2020-01-01 UTC

  // Embedded RSA-2048 Public Key for "App Download APK" (admin_keygen/keys/public.pem)
  static const String _rsaModulusHex =
      'bbe5777b463ec8cef9115459b6432405a63a4c74b1063cebab05b70673c6d2ff'
      '6b0fc12d70af790c149667cc6e9ed4cbe2d64ef999afb9ca32eab0072f9381a6'
      '02bf9b5a7bc963c1045907c5c4e371d813d1530a2c36e25722a8995f8ceadc1e'
      '653b09f9f8f2f4b4ed0622977dde742fa8771a3520f19d2b18c0878dcab88595'
      'e734cfeb95199eed040627a5fc780ad9ebdda2ec647e05bda78b0ee029797aa1'
      'a57ff2d71d8977ddcb3025723b89a27c6ec72924c1d88b032211ca9f27d91322'
      '4ec08c0b708e715d57749911252a587fe13eb05adfc5cdac03db9842701e572d'
      'bc7cd34ddd49386e436f62cffa676601e98e2eeb6567db58d5534e87fd2e26b1';
  static final BigInt _rsaN = BigInt.parse(_rsaModulusHex, radix: 16);
  static final BigInt _rsaE = BigInt.from(65537);
  static const int _rsaKeyBytes = 256;

  // DER DigestInfo prefix for SHA-256 (RFC 8017 Section 9.2)
  static const List<int> _sha256DigestInfoPrefix = [
    0x30, 0x31, 0x30, 0x0d, 0x06, 0x09, 0x60, 0x86,
    0x48, 0x01, 0x65, 0x03, 0x04, 0x02, 0x01, 0x05,
    0x00, 0x04, 0x20,
  ];

  LicenseState _state = LicenseState.unauthenticated();
  LicenseState get state => _state;
  bool _isChecking = true;
  bool get isChecking => _isChecking;

  String? _cachedMachineCode;
  String? _cachedDeviceHash;

  Future<void> init() async {
    await getMachineCode();
    await checkLicense();
  }

  /// Normalize a 16-char code into XXXX-XXXX-XXXX-XXXX format
  static String normalizeMachineCode(String value) {
    final raw = value.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    if (raw.length != 16) return '';
    return '${raw.substring(0, 4)}-${raw.substring(4, 8)}-${raw.substring(8, 12)}-${raw.substring(12, 16)}';
  }

  static String _machineCodeFromDigest(List<int> digestBytes) {
    final buf = StringBuffer();
    for (int i = 0; i < 16; i++) {
      final val = ((digestBytes[i * 2] & 0xff) << 8) | (digestBytes[i * 2 + 1] & 0xff);
      buf.write(_machineAlphabet[val % _machineAlphabet.length]);
    }
    final raw = buf.toString();
    return '${raw.substring(0, 4)}-${raw.substring(4, 8)}-${raw.substring(8, 12)}-${raw.substring(12, 16)}';
  }

  /// Get deterministic hardware-bound Machine Code (e.g. XNAB-MANJ-8GHS-0PHS)
  Future<String> getMachineCode() async {
    if (_cachedMachineCode != null && _cachedMachineCode!.length == 19) {
      return _cachedMachineCode!;
    }

    // 1. Try Android hardware identity via MethodChannel (survives reinstalls on same device)
    if (Platform.isAndroid) {
      try {
        final rawId = await _storageChannel.invokeMethod<String>('getAndroidId');
        if (rawId != null && rawId.trim().isNotEmpty && !rawId.startsWith('|')) {
          final digest = sha256.convert(utf8.encode('$productId\u0000${rawId.trim()}')).bytes;
          final code = _machineCodeFromDigest(digest);
          _cachedMachineCode = code;
          return code;
        }
      } catch (e) {
        debugPrint('[LicenseService] getAndroidId fallback: $e');
      }
    }

    // 2. Fallback: persist deterministic machine code in app documents directory
    try {
      final appDir = await getApplicationDocumentsDirectory();
      final file = File(p.join(appDir.path, '.trabekprey_machine_code'));
      if (await file.exists()) {
        final normalized = normalizeMachineCode(await file.readAsString());
        if (normalized.isNotEmpty) {
          _cachedMachineCode = normalized;
          return normalized;
        }
      }
      final rand = Random.secure();
      final randomBytes = List<int>.generate(32, (_) => rand.nextInt(256));
      final digest = sha256.convert(randomBytes).bytes;
      final code = _machineCodeFromDigest(digest);
      await file.writeAsString(code);
      _cachedMachineCode = code;
      return code;
    } catch (_) {
      final digest = sha256.convert(utf8.encode('fallback_${DateTime.now().millisecondsSinceEpoch}')).bytes;
      final code = _machineCodeFromDigest(digest);
      _cachedMachineCode = code;
      return code;
    }
  }

  /// Backward-compatible 64-char hex device hash for bridge requests
  Future<String> getDeviceHash() async {
    if (_cachedDeviceHash != null && _cachedDeviceHash!.length == 64) {
      return _cachedDeviceHash!;
    }
    final code = await getMachineCode();
    _cachedDeviceHash = sha256.convert(utf8.encode('$productId:$code')).toString().toLowerCase();
    return _cachedDeviceHash!;
  }

  /// Extract payload.signature token even if user pasted the entire Admin message
  static String extractLicenseToken(String rawText) {
    final text = rawText.trim();
    if (text.isEmpty) return '';
    final tokenRegex = RegExp(r'([A-Za-z0-9_-]{20,}\.[A-Za-z0-9_-]{100,})');
    final direct = tokenRegex.firstMatch(text);
    if (direct != null) return direct.group(1)!;
    final compact = text.replaceAll(RegExp(r'\s+'), '');
    final compactMatch = tokenRegex.firstMatch(compact);
    if (compactMatch != null) return compactMatch.group(1)!;
    return text;
  }

  static List<int>? _b64urlDecode(String value) {
    try {
      final normalized = base64Url.normalize(value.trim());
      return base64Url.decode(normalized);
    } catch (_) {
      return null;
    }
  }

  static BigInt _bytesToBigInt(List<int> bytes) {
    var result = BigInt.zero;
    for (final b in bytes) {
      result = (result << 8) | BigInt.from(b & 0xff);
    }
    return result;
  }

  static List<int> _bigIntToBytes(BigInt value, int length) {
    final out = List<int>.filled(length, 0);
    var v = value;
    for (int i = length - 1; i >= 0; i--) {
      out[i] = (v & BigInt.from(0xff)).toInt();
      v = v >> 8;
    }
    if (v != BigInt.zero) {
      return const [];
    }
    return out;
  }

  /// Verify RSASSA-PKCS1-v1_5 SHA-256 signature (matches jsrsasign SHA256withRSA)
  static bool verifyRsaSha256Signature(List<int> messageBytes, List<int> signatureBytes) {
    if (signatureBytes.length != _rsaKeyBytes) return false;
    final sigInt = _bytesToBigInt(signatureBytes);
    if (sigInt < BigInt.zero || sigInt >= _rsaN) return false;

    final recoveredInt = sigInt.modPow(_rsaE, _rsaN);
    final em = _bigIntToBytes(recoveredInt, _rsaKeyBytes);
    if (em.length != _rsaKeyBytes) return false;

    final digest = sha256.convert(messageBytes).bytes;
    final t = <int>[..._sha256DigestInfoPrefix, ...digest];
    final psLen = _rsaKeyBytes - t.length - 3;
    if (psLen < 8) return false;

    final expected = <int>[
      0x00,
      0x01,
      ...List<int>.filled(psLen, 0xff),
      0x00,
      ...t,
    ];
    if (expected.length != em.length) return false;

    var diff = 0;
    for (int i = 0; i < em.length; i++) {
      diff |= (em[i] ^ expected[i]);
    }
    return diff == 0;
  }

  /// Verify offline license code against email, device Machine Code, RSA key, tool ID, and expiry
  LicenseActivationResult _verifyOfflinePayload({
    required String email,
    required String rawLicenseCode,
    required String expectedMachineCode,
    int? lastSeenAt,
    required void Function(DateTime expiresAt, String cleanEmail, String token) onVerified,
  }) {
    final cleanEmail = email.trim().toLowerCase();
    final emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
    if (cleanEmail.isEmpty || !emailRegex.hasMatch(cleanEmail)) {
      return const LicenseActivationResult(
        ok: false,
        code: 'EMAIL_INVALID',
        errorMessage: 'សូមបញ្ចូល Gmail ឱ្យបានត្រឹមត្រូវ (ឧ. example@gmail.com)។',
      );
    }

    final token = extractLicenseToken(rawLicenseCode);
    final parts = token.split('.');
    if (parts.length != 2) {
      return const LicenseActivationResult(
        ok: false,
        code: 'LICENSE_FORMAT_INVALID',
        errorMessage: 'ទម្រង់ License Code មិនត្រឹមត្រូវទេ! សូម Copy License Code ពី Admin មកបញ្ចូលឱ្យពេញ។',
      );
    }

    final payloadBytes = _b64urlDecode(parts[0]);
    final sigBytes = _b64urlDecode(parts[1]);
    if (payloadBytes == null || sigBytes == null) {
      return const LicenseActivationResult(
        ok: false,
        code: 'LICENSE_FORMAT_INVALID',
        errorMessage: 'License Code មិនត្រឹមត្រូវ ឬបាត់តួអក្សរ! សូម Copy មកបញ្ចូលម្ដងទៀត។',
      );
    }

    // 1. Cryptographic RSA-2048 signature verification
    if (!verifyRsaSha256Signature(payloadBytes, sigBytes)) {
      return const LicenseActivationResult(
        ok: false,
        code: 'SIGNATURE_INVALID',
        errorMessage: 'License Code មិនត្រឹមត្រូវ ឬមិនមែនសម្រាប់ App Download APK ទេ!',
      );
    }

    // 2. Parse JSON payload
    Map<String, dynamic> payload;
    try {
      final decoded = jsonDecode(utf8.decode(payloadBytes));
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('not map');
      }
      payload = decoded;
    } catch (_) {
      return const LicenseActivationResult(
        ok: false,
        code: 'PAYLOAD_INVALID',
        errorMessage: 'ទិន្នន័យក្នុង License Code មិនត្រឹមត្រូវទេ!',
      );
    }

    // 3. Tool ID verification
    final payloadTool = (payload['tool'] as String? ?? '').trim();
    if (payloadTool != productId) {
      return const LicenseActivationResult(
        ok: false,
        code: 'TOOL_MISMATCH',
        errorMessage: 'License Code នេះសម្រាប់កម្មវិធីផ្សេង មិនមែនសម្រាប់ App Download APK ទេ!',
      );
    }

    // 4. Strict Gmail match
    final payloadEmail = (payload['email'] as String? ?? '').trim().toLowerCase();
    if (payloadEmail.isEmpty || payloadEmail != cleanEmail) {
      return const LicenseActivationResult(
        ok: false,
        code: 'EMAIL_MISMATCH',
        errorMessage: 'Gmail មិនត្រូវគ្នាជាមួយ License Code នេះទេ! សូមវាយ Gmail ឱ្យដូចអ្វីដែលបានផ្ញើទៅ Admin។',
      );
    }

    // 5. Strict 1-Device Machine Code match
    final payloadHwid = normalizeMachineCode(payload['hwid'] as String? ?? '');
    if (payloadHwid.isEmpty || payloadHwid != expectedMachineCode) {
      return const LicenseActivationResult(
        ok: false,
        code: 'DEVICE_MISMATCH',
        errorMessage: 'License Code នេះសម្រាប់ទូរសព្ទផ្សេង (Code ១ ប្រើបានតែ ១ Device ប៉ុណ្ណោះ)!',
      );
    }

    // 6. Expiry & clock rollback checks
    final expNum = payload['exp'];
    if (expNum is! num) {
      return const LicenseActivationResult(
        ok: false,
        code: 'EXPIRY_INVALID',
        errorMessage: 'កាលបរិច្ឆេទផុតកំណត់ក្នុង License មិនត្រឹមត្រូវទេ។',
      );
    }
    final expUnix = expNum.toInt();
    final nowUnix = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (nowUnix < _minReasonableUnixTime) {
      return const LicenseActivationResult(
        ok: false,
        code: 'CLOCK_INVALID',
        errorMessage: 'ម៉ោងលើទូរសព្ទមិនត្រឹមត្រូវ! សូមកំណត់ថ្ងៃខែឆ្នាំឱ្យត្រឹមត្រូវជាមុនសិន។',
      );
    }
    if (lastSeenAt != null && nowUnix + _clockRollbackToleranceSeconds < lastSeenAt) {
      return const LicenseActivationResult(
        ok: false,
        code: 'CLOCK_ROLLBACK',
        errorMessage: 'រកឃើញការប្ដូរម៉ោងទូរសព្ទថយក្រោយ! សូមកំណត់ម៉ោងឱ្យត្រឹមត្រូវឡើងវិញ។',
      );
    }
    if (nowUnix >= expUnix) {
      return const LicenseActivationResult(
        ok: false,
        code: 'LICENSE_EXPIRED',
        errorMessage: 'License បានផុតកំណត់ហើយ! សូមទាក់ទង Admin ដើម្បីបន្តសុពលភាព។',
      );
    }

    final expiresAt = DateTime.fromMillisecondsSinceEpoch(expUnix * 1000, isUtc: true).toLocal();
    onVerified(expiresAt, payloadEmail, token);
    return const LicenseActivationResult(ok: true);
  }

  /// Activate with User Gmail + License Code from Admin
  Future<LicenseActivationResult> activateLicense({
    required String email,
    required String licenseCode,
  }) async {
    final machineCode = await getMachineCode();
    DateTime? verifiedExp;
    String verifiedEmail = '';
    String verifiedToken = '';

    final result = _verifyOfflinePayload(
      email: email,
      rawLicenseCode: licenseCode,
      expectedMachineCode: machineCode,
      onVerified: (exp, cleanEmail, token) {
        verifiedExp = exp;
        verifiedEmail = cleanEmail;
        verifiedToken = token;
      },
    );

    if (!result.ok || verifiedExp == null) {
      _state = LicenseState.unauthenticated(result.code, result.errorMessage, machineCode);
      notifyListeners();
      return result;
    }

    final nowUnix = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    await _saveCredentials(verifiedEmail, verifiedToken, nowUnix);
    _state = LicenseState.active(
      email: verifiedEmail,
      machineCode: machineCode,
      expiresAt: verifiedExp!,
      isOffline: true,
    );
    notifyListeners();
    return const LicenseActivationResult(ok: true);
  }

  /// Verify saved offline license on startup
  Future<LicenseState> checkLicense() async {
    _isChecking = true;
    notifyListeners();

    final machineCode = await getMachineCode();
    try {
      final creds = await _loadSavedCredentials();
      final savedEmail = creds['email'] as String?;
      final savedCode = creds['license_code'] as String?;
      final lastSeenRaw = creds['last_seen_at'];
      final lastSeenAt = lastSeenRaw is num ? lastSeenRaw.toInt() : null;

      if (savedEmail == null || savedEmail.isEmpty || savedCode == null || savedCode.isEmpty) {
        _state = LicenseState.unauthenticated(null, null, machineCode);
        return _state;
      }

      DateTime? verifiedExp;
      String verifiedEmail = '';
      String verifiedToken = '';

      final res = _verifyOfflinePayload(
        email: savedEmail,
        rawLicenseCode: savedCode,
        expectedMachineCode: machineCode,
        lastSeenAt: lastSeenAt,
        onVerified: (exp, cleanEmail, token) {
          verifiedExp = exp;
          verifiedEmail = cleanEmail;
          verifiedToken = token;
        },
      );

      if (res.ok && verifiedExp != null) {
        final nowUnix = DateTime.now().millisecondsSinceEpoch ~/ 1000;
        final nextSeen = lastSeenAt != null && lastSeenAt > nowUnix ? lastSeenAt : nowUnix;
        await _saveCredentials(verifiedEmail, verifiedToken, nextSeen);
        _state = LicenseState.active(
          email: verifiedEmail,
          machineCode: machineCode,
          expiresAt: verifiedExp!,
          isOffline: true,
        );
      } else {
        _state = LicenseState.unauthenticated(res.code, res.errorMessage, machineCode);
      }
    } catch (_) {
      _state = LicenseState.unauthenticated(null, null, machineCode);
    } finally {
      _isChecking = false;
      notifyListeners();
    }
    return _state;
  }

  /// Remove local license from this device
  Future<void> logout() async {
    final machineCode = await getMachineCode();
    await _clearCredentials();
    _state = LicenseState.unauthenticated(null, null, machineCode);
    notifyListeners();
  }

  Future<File> _getCredsFile() async {
    final appDir = await getApplicationDocumentsDirectory();
    return File(p.join(appDir.path, '.trabekprey_offline_license.json'));
  }

  Future<void> _saveCredentials(String email, String licenseCode, int lastSeenAt) async {
    try {
      final file = await _getCredsFile();
      await file.writeAsString(jsonEncode({
        'version': 2,
        'email': email,
        'license_code': licenseCode,
        'last_seen_at': lastSeenAt,
      }));
    } catch (_) {}
  }

  Future<Map<String, dynamic>> _loadSavedCredentials() async {
    try {
      final file = await _getCredsFile();
      if (await file.exists()) {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map<String, dynamic>) {
          return decoded;
        }
      }
    } catch (_) {}
    return {};
  }

  Future<void> _clearCredentials() async {
    try {
      final file = await _getCredsFile();
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }
}
