import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/app_update_service.dart';
import '../services/license_service.dart';
import '../theme/app_theme.dart';
import '../utils/url_helper.dart';
import '../widgets/app_update_dialog.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final LicenseService _licenseService = LicenseService.instance;
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _codeController = TextEditingController();

  String _machineCode = 'កំពុងបង្កើត...';
  bool _isActivating = false;
  bool _isCheckingUpdate = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadMachineCode();
    AppUpdateService.initVersion().then((_) {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        AppUpdateDialog.checkAndShowAuto(
          context,
          delay: const Duration(milliseconds: 500),
          ignoreDismissed: true,
        );
      }
    });
  }

  Future<void> _manualCheckUpdate() async {
    if (_isCheckingUpdate) return;
    setState(() => _isCheckingUpdate = true);
    try {
      final info = await AppUpdateService().checkForUpdate();
      if (!mounted) return;
      if (info.hasUpdate) {
        await AppUpdateDialog.show(context, info);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('អ្នកកំពុងប្រើ Version ថ្មីបំផុត (v${AppUpdateService.currentVersion}) រួចហើយ!'),
            backgroundColor: const Color(0xFF0F2636),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('មិនអាចពិនិត្យ Update បានទេ សូមពិនិត្យអ៊ីនធឺណិត!'),
            backgroundColor: Color(0xFF3A1219),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isCheckingUpdate = false);
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _loadMachineCode() async {
    final code = await _licenseService.getMachineCode();
    if (mounted) {
      setState(() {
        _machineCode = code;
      });
    }
  }

  void _copyMachineCode() {
    Clipboard.setData(ClipboardData(text: _machineCode));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('បានចម្លងកូដម៉ាស៊ីន៖ $_machineCode'),
        backgroundColor: const Color(0xFF0F2636),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _copyForAdmin() {
    final email = _emailController.text.trim().isNotEmpty
        ? _emailController.text.trim()
        : '(សូមបញ្ចូល Gmail របស់អ្នក)';
    final text = 'Tools: App Download APK\nMachine Code: $_machineCode\nGmail: $email';
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('បានចម្លង (កូដម៉ាស៊ីន + Gmail) រួចរាល់! សូមផ្ញើទៅកាន់ Admin'),
        backgroundColor: Color(0xFF0F2636),
        duration: Duration(seconds: 3),
      ),
    );
  }

  Future<void> _pasteLicenseCode() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty) return;
    _codeController.text = text;
    if (_emailController.text.trim().isEmpty) {
      final m = RegExp(r'Gmail[^:\n]*:\s*([^\s\n]+@[^\s\n]+)', caseSensitive: false).firstMatch(text);
      if (m != null && m.group(1) != null) {
        _emailController.text = m.group(1)!.trim();
      }
    }
    if (mounted) {
      setState(() => _errorMessage = null);
    }
  }

  Future<void> _activate() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _isActivating = true;
      _errorMessage = null;
    });

    final res = await _licenseService.activateLicense(
      email: _emailController.text.trim(),
      licenseCode: _codeController.text.trim(),
    );

    if (!mounted) return;
    setState(() {
      _isActivating = false;
      if (!res.ok) {
        _errorMessage = res.errorMessage ?? 'License Code ឬ Gmail មិនត្រឹមត្រូវទេ!';
      }
    });
  }

  void _contactTelegram() async {
    await openSafeUrl(LicenseService.contactUrl);
  }

  @override
  Widget build(BuildContext context) {
    final state = _licenseService.state;
    final displayError = _errorMessage ?? state.denialMessage;

    return Scaffold(
      backgroundColor: AppTheme.bgDark,
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.4),
            radius: 1.2,
            colors: [
              Color(0xFF132342),
              Color(0xFF090D16),
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // App Icon / Logo
                  Container(
                    width: 88,
                    height: 88,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(22),
                      boxShadow: [
                        BoxShadow(
                          color: AppTheme.cyanAccent.withOpacity(0.25),
                          blurRadius: 22,
                          spreadRadius: 2,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(22),
                      child: Image.asset(
                        'assets/Trabekprey_DL_App.png',
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Image.asset(
                          'assets/Trabekprey.png',
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const Icon(
                            Icons.download_for_offline_rounded,
                            size: 72,
                            color: AppTheme.cyanAccent,
                          ),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 14),

                  const Text(
                    'App Download APK',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                      letterSpacing: 0.4,
                    ),
                  ),

                  const SizedBox(height: 4),

                  const Text(
                    'Activate License ដោយប្រើកូដម៉ាស៊ីន + Gmail',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppTheme.textSecondary,
                    ),
                  ),

                  const SizedBox(height: 14),

                  // Single Device Badge
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF16233B),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppTheme.cyanAccent.withOpacity(0.35)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.devices_other, size: 15, color: AppTheme.cyanAccent),
                        SizedBox(width: 6),
                        Text(
                          'License Code ១ ប្រើបានតែលើ ១ Device ប៉ុណ្ណោះ',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.cyanAccent,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Machine Code Card
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF101B2E),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppTheme.cyanAccent.withOpacity(0.4)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'កូដម៉ាស៊ីនរបស់អ្នក (Machine Code):',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AppTheme.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: SelectableText(
                                _machineCode,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 17,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1.4,
                                  color: AppTheme.cyanAccent,
                                ),
                              ),
                            ),
                            ElevatedButton.icon(
                              onPressed: _copyMachineCode,
                              icon: const Icon(Icons.copy_rounded, size: 15),
                              label: const Text('ចម្លង', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.cyanAccent.withOpacity(0.18),
                                foregroundColor: AppTheme.cyanAccent,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 14),

                  // Error Box
                  if (displayError != null && displayError.isNotEmpty) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF38121A),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppTheme.redDanger.withOpacity(0.6)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.error_outline, color: AppTheme.redDanger, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              displayError,
                              style: const TextStyle(
                                color: Color(0xFFFECDD3),
                                fontSize: 12,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  // Gmail Field
                  Align(
                    alignment: Alignment.centerLeft,
                    child: const Text(
                      'Gmail របស់អ្នក (ត្រូវដូច Gmail ដែលផ្ញើទៅ Admin):',
                      style: TextStyle(fontSize: 12, color: AppTheme.textSecondary, fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    style: const TextStyle(color: Colors.white, fontSize: 14),
                    decoration: InputDecoration(
                      hintText: 'example@gmail.com',
                      hintStyle: TextStyle(color: Colors.white.withOpacity(0.35)),
                      prefixIcon: const Icon(Icons.email_outlined, color: AppTheme.cyanAccent, size: 20),
                      filled: true,
                      fillColor: const Color(0xFF11192B),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppTheme.cardBorder),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppTheme.cardBorder),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppTheme.cyanAccent, width: 1.4),
                      ),
                    ),
                  ),

                  const SizedBox(height: 14),

                  // License Code Field
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'License Code ពី Admin:',
                        style: TextStyle(fontSize: 12, color: AppTheme.textSecondary, fontWeight: FontWeight.w600),
                      ),
                      TextButton.icon(
                        onPressed: _pasteLicenseCode,
                        icon: const Icon(Icons.content_paste_rounded, size: 15, color: AppTheme.cyanAccent),
                        label: const Text('Paste', style: TextStyle(fontSize: 12, color: AppTheme.cyanAccent)),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _codeController,
                    minLines: 3,
                    maxLines: 5,
                    style: const TextStyle(color: Colors.white, fontSize: 12, fontFamily: 'monospace'),
                    decoration: InputDecoration(
                      hintText: 'បិទភ្ជាប់ License Code ដែល Admin បានផ្ញើមកទីនេះ...',
                      hintStyle: TextStyle(color: Colors.white.withOpacity(0.35), fontFamily: null),
                      filled: true,
                      fillColor: const Color(0xFF11192B),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppTheme.cardBorder),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppTheme.cardBorder),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppTheme.cyanAccent, width: 1.4),
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Activate Button
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton.icon(
                      onPressed: _isActivating ? null : _activate,
                      icon: _isActivating
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.vpn_key_rounded, size: 20),
                      label: Text(
                        _isActivating ? 'កំពុងផ្ទៀងផ្ទាត់...' : 'Activate License',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.cyanAccent,
                        foregroundColor: const Color(0xFF05131E),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),

                  const SizedBox(height: 10),

                  // Copy Machine Code + Gmail for Admin
                  SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: OutlinedButton.icon(
                      onPressed: _copyForAdmin,
                      icon: const Icon(Icons.send_rounded, size: 17, color: AppTheme.cyanAccent),
                      label: const Text(
                        'ចម្លង (កូដម៉ាស៊ីន + Gmail) ផ្ញើទៅ Admin',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: AppTheme.cyanAccent),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: AppTheme.cyanAccent.withOpacity(0.5)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),

                  const SizedBox(height: 10),

                  // Contact Admin on Telegram
                  SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: OutlinedButton.icon(
                      onPressed: _contactTelegram,
                      icon: const Icon(Icons.telegram, size: 20, color: Color(0xFF24A1DE)),
                      label: const Text(
                        'ទាក់ទង Admin តាម Telegram (@rorn_daro)',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF24A1DE),
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Color(0xFF24A1DE), width: 1.2),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),

                  const SizedBox(height: 14),

                  const Text(
                    'សូមផ្ញើ កូដម៉ាស៊ីន + Gmail របស់អ្នកទៅកាន់ Admin ដើម្បីទទួលយក License Code។\nបើខុស Gmail ឬប្តូរទូរសព្ទ Code នឹងមិនអាចប្រើបានទេ។',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      color: AppTheme.textMuted,
                      height: 1.45,
                    ),
                  ),

                  const SizedBox(height: 10),

                  // Version badge + manual check for update on LoginScreen
                  Center(
                    child: TextButton.icon(
                      onPressed: _isCheckingUpdate ? null : _manualCheckUpdate,
                      icon: _isCheckingUpdate
                          ? const SizedBox(
                              width: 13,
                              height: 13,
                              child: CircularProgressIndicator(
                                strokeWidth: 1.8,
                                color: AppTheme.cyanAccent,
                              ),
                            )
                          : const Icon(
                              Icons.system_update_rounded,
                              size: 15,
                              color: AppTheme.cyanAccent,
                            ),
                      label: Text(
                        _isCheckingUpdate
                            ? 'កំពុងពិនិត្យ Version ថ្មី...'
                            : 'ពិនិត្យ Update (v${AppUpdateService.currentVersion})',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.cyanAccent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
