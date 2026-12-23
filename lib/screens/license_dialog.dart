import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/license_service.dart';
import '../theme/app_theme.dart';
import '../utils/url_helper.dart';

class LicenseDialog extends StatefulWidget {
  const LicenseDialog({super.key});

  @override
  State<LicenseDialog> createState() => _LicenseDialogState();
}

class _LicenseDialogState extends State<LicenseDialog> {
  final LicenseService _licenseService = LicenseService.instance;
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _codeController = TextEditingController();

  String _machineCode = '----';
  bool _showActivateForm = false;
  bool _isActivating = false;
  String? _statusMessage;
  bool _isError = false;

  @override
  void initState() {
    super.initState();
    _emailController.text = _licenseService.state.email ?? '';
    _showActivateForm = !_licenseService.state.isLoggedIn;
    _loadMachineCode();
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
      setState(() => _machineCode = code);
    }
  }

  Future<void> _activate() async {
    setState(() {
      _isActivating = true;
      _statusMessage = null;
      _isError = false;
    });

    final res = await _licenseService.activateLicense(
      email: _emailController.text.trim(),
      licenseCode: _codeController.text.trim(),
    );

    if (!mounted) return;
    setState(() {
      _isActivating = false;
      if (res.ok) {
        _isError = false;
        _statusMessage = 'Activate License បានជោគជ័យ!';
        _showActivateForm = false;
        _codeController.clear();
      } else {
        _isError = true;
        _statusMessage = res.errorMessage ?? 'License Code ឬ Gmail មិនត្រឹមត្រូវទេ!';
      }
    });
  }

  void _contactTelegram() async {
    await openSafeUrl(LicenseService.contactUrl);
  }

  @override
  Widget build(BuildContext context) {
    final state = _licenseService.state;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppTheme.bgDark,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppTheme.cardBorder, width: 1.2),
          boxShadow: [
            BoxShadow(
              color: AppTheme.cyanAccent.withOpacity(0.15),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.asset(
                  'assets/Trabekprey_DL_App.png',
                  width: 60,
                  height: 60,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const Icon(
                    Icons.verified_user,
                    size: 60,
                    color: AppTheme.cyanAccent,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'App Download APK License',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'ប្រព័ន្ធអាជ្ញាប័ណ្ណប្រើប្រាស់ (Offline Device Key)',
                style: TextStyle(fontSize: 11.5, color: AppTheme.textSecondary),
              ),
              const SizedBox(height: 14),

              // Status Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.cardBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: state.isLoggedIn ? AppTheme.greenSuccess : AppTheme.amberWarning,
                    width: 0.9,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      state.isLoggedIn ? Icons.check_circle : Icons.warning_amber_rounded,
                      color: state.isLoggedIn ? AppTheme.greenSuccess : AppTheme.amberWarning,
                      size: 26,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            state.isLoggedIn ? 'អាជ្ញាប័ណ្ណសកម្ម (Active)' : 'មិនទាន់ Activate',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: state.isLoggedIn ? AppTheme.greenSuccess : AppTheme.amberWarning,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            state.isLoggedIn
                                ? 'Gmail: ${state.email}\nនៅសល់: ${state.remainingDays} ថ្ងៃ'
                                : 'សូមផ្ញើកូដម៉ាស៊ីន + Gmail ទៅកាន់ Admin',
                            style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // Machine Code Row
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFF101B2E),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.cyanAccent.withOpacity(0.35)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'កូដម៉ាស៊ីន (Machine Code):',
                            style: TextStyle(fontSize: 10.5, color: AppTheme.textSecondary),
                          ),
                          const SizedBox(height: 2),
                          SelectableText(
                            _machineCode,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.cyanAccent,
                              letterSpacing: 1.1,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: _machineCode));
                        setState(() {
                          _isError = false;
                          _statusMessage = 'បានចម្លងកូដម៉ាស៊ីន៖ $_machineCode';
                        });
                      },
                      icon: const Icon(Icons.copy, size: 18, color: AppTheme.cyanAccent),
                      tooltip: 'ចម្លងកូដម៉ាស៊ីន',
                    ),
                  ],
                ),
              ),

              if (_statusMessage != null) ...[
                const SizedBox(height: 10),
                Text(
                  _statusMessage!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: _isError ? AppTheme.redDanger : AppTheme.greenSuccess,
                  ),
                ),
              ],

              if (_showActivateForm) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: InputDecoration(
                    labelText: 'Gmail របស់អ្នក',
                    labelStyle: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                    hintText: 'example@gmail.com',
                    filled: true,
                    fillColor: const Color(0xFF11192B),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _codeController,
                  minLines: 2,
                  maxLines: 4,
                  style: const TextStyle(color: Colors.white, fontSize: 11.5, fontFamily: 'monospace'),
                  decoration: InputDecoration(
                    labelText: 'License Code ពី Admin',
                    labelStyle: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                    filled: true,
                    fillColor: const Color(0xFF11192B),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: ElevatedButton.icon(
                    onPressed: _isActivating ? null : _activate,
                    icon: const Icon(Icons.vpn_key_rounded, size: 18),
                    label: Text(
                      _isActivating ? 'កំពុងផ្ទៀងផ្ទាត់...' : 'Activate License',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.cyanAccent,
                      foregroundColor: const Color(0xFF05131E),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
              ] else ...[
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  height: 42,
                  child: OutlinedButton.icon(
                    onPressed: () => setState(() => _showActivateForm = true),
                    icon: const Icon(Icons.key_rounded, size: 16, color: AppTheme.cyanAccent),
                    label: const Text('ប្ដូរ License Key ថ្មី', style: TextStyle(color: AppTheme.cyanAccent, fontSize: 13)),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: AppTheme.cyanAccent),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
              ],

              if (state.isLoggedIn) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  height: 42,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      await _licenseService.logout();
                      if (mounted) Navigator.pop(context);
                    },
                    icon: const Icon(Icons.logout, size: 16, color: AppTheme.redDanger),
                    label: const Text('ដក License Key ចេញ (Logout)', style: TextStyle(color: AppTheme.redDanger, fontSize: 13)),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: AppTheme.redDanger.withOpacity(0.5)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                height: 40,
                child: TextButton.icon(
                  onPressed: _contactTelegram,
                  icon: const Icon(Icons.telegram, size: 18, color: Color(0xFF24A1DE)),
                  label: const Text('ទាក់ទង Admin (@rorn_daro)', style: TextStyle(color: Color(0xFF24A1DE), fontSize: 12.5)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
