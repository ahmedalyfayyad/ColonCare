// FILE: lib/features/profile/presentation/pages/profile_page.dart
import 'package:coloncare/core/di/injector.dart';
import 'package:coloncare/core/navigation/app_router.dart';
import 'package:coloncare/core/services/api_base_url_service.dart';
import 'package:coloncare/core/utils/app_animations.dart';
import 'package:coloncare/core/utils/app_haptics.dart';
import 'package:coloncare/core/utils/doctor_phone_helper.dart';
import 'package:coloncare/features/auth/domain/entities/user_en.dart';
import 'package:coloncare/features/auth/presentation/controllers/auth_controller.dart';
import 'package:coloncare/features/profile/presentation/widgets/doctor_phone_dialog.dart';
import 'package:coloncare/features/profile/presentation/widgets/edit_profile_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/services.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final AuthController _authController = Get.find<AuthController>();
  final RxnString _doctorPhoneNumber = RxnString();
  final RxBool _isLoadingPhone = false.obs;
  late User _currentUser;

  final TextEditingController _apiBaseUrlController = TextEditingController();
  final TextEditingController _apiSecretController = TextEditingController();
  final TextEditingController _openAiKeyController = TextEditingController();
  bool _testingBackendConnection = false;

  @override
  void initState() {
    super.initState();
    _apiBaseUrlController.text = getIt<ApiBaseUrlService>().baseUrlOrNull ?? '';
    _openAiKeyController.text = getIt<ApiBaseUrlService>().openAiApiKeyOrNull ?? '';
    _loadDoctorPhone();
  }

  @override
  void dispose() {
    _apiBaseUrlController.dispose();
    _apiSecretController.dispose();
    _openAiKeyController.dispose();
    super.dispose();
  }

  Future<void> _loadDoctorPhone() async {
    print('🔍 Loading doctor phone number...');
    _isLoadingPhone.value = true;

    try {
      _doctorPhoneNumber.value = await DoctorPhoneHelper.getDoctorPhoneNumber();
      print('📱 Loaded doctor phone: ${_doctorPhoneNumber.value}');
    } catch (e) {
      print('❌ Error loading doctor phone: $e');
    } finally {
      if (mounted) {
        _isLoadingPhone.value = false;
      }
    }
  }

  Future<void> _saveDoctorPhone(String phone) async {
    print('💾 Saving doctor phone: $phone');
    _isLoadingPhone.value = true;

    try {
      final saved = await DoctorPhoneHelper.saveDoctorPhone(phone);
      if (saved) {
        _doctorPhoneNumber.value = phone;
        print('✅ Doctor phone saved successfully');

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Doctor phone number saved!'),
              backgroundColor: Colors.green,
              duration: Duration(seconds: 2),
            ),
          );
        }
      }
    } catch (e) {
      print('❌ Error saving doctor phone: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        _isLoadingPhone.value = false;
      }
    }
  }

  Future<void> _showAddEditDoctorPhoneDialog() async {
    AppHaptics.light();
    final result = await showDialog<String>(
      context: context,
      builder: (context) => DoctorPhoneDialog(
        initialPhone: _doctorPhoneNumber.value,
      ),
    );

    if (result != null && result.isNotEmpty) {
      await _saveDoctorPhone(result);
    }
  }

  Future<void> _callDoctor() async {
    AppHaptics.light();
    if (_doctorPhoneNumber.value == null || _doctorPhoneNumber.value!.isEmpty) {
      await _showAddEditDoctorPhoneDialog();
      return;
    }

    final phone = _doctorPhoneNumber.value!;
    final sanitizedNumber = phone.replaceAll(RegExp(r'[^\d+]'), '');
    final phoneUrl = Uri.parse('tel:$sanitizedNumber');

    final shouldCall = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Call Doctor'),
        content: Text('Do you want to call $phone?'),
        actions: [
          TextButton(
            onPressed: () {
              AppHaptics.light();
              Navigator.pop(context, false);
            },
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              AppHaptics.medium();
              Navigator.pop(context, true);
            },
            child: const Text('Call'),
          ),
        ],
      ),
    );

    if (shouldCall == true) {
      try {
        if (await canLaunchUrl(phoneUrl)) {
          await launchUrl(phoneUrl);
        } else {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Could not launch phone app'),
              backgroundColor: Colors.red,
            ),
          );
        }
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to make call: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
        if (_authController.isLoading.value) {
          return const Center(child: CircularProgressIndicator());
        }

        final user = _authController.currentUser.value;
        if (user == null) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error_outline, size: 64, color: Colors.red),
                const SizedBox(height: 16),
                const Text(
                  'Please log in to view profile',
                  style: TextStyle(fontSize: 18),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () {
                    AppHaptics.medium();
                    Navigator.pushNamedAndRemoveUntil(
                      context,
                      AppRouter.login,
                          (route) => false,
                    );
                  },
                  child: const Text('Go to Login'),
                ),
              ],
            ),
          );
        }

        _currentUser = user;
        return Scaffold(
          backgroundColor: Colors.white,
          appBar: AppBar(
            title: const Text('Profile'),
            leading: const Icon(Icons.person_3_outlined),
          ),
          body: _buildProfileContent(context, user),
        );
      });
  }

  Widget _buildProfileContent(BuildContext context, User user) {
    return RefreshIndicator(
      onRefresh: () async {
        await _loadDoctorPhone();
      },
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // Profile Header
            FadeInAnimation(
              child: _buildProfileHeader(context, user),
            ),
            const SizedBox(height: 32),

            // Personal Information Section
            FadeInAnimation(
              duration: const Duration(milliseconds: 100),
              child: _buildPersonalInfoSection(context, user),
            ),
            const SizedBox(height: 24),

            // Doctor Information Section
            FadeInAnimation(
              duration: const Duration(milliseconds: 200),
              child: _buildDoctorInfoSection(context),
            ),
            const SizedBox(height: 24),

            // Backend API (LAN server)
            FadeInAnimation(
              duration: const Duration(milliseconds: 250),
              child: _buildBackendConnectionSection(context),
            ),
            const SizedBox(height: 24),

            // Health Check Settings Section
            FadeInAnimation(
              duration: const Duration(milliseconds: 300),
              child: _buildHealthCheckSettings(context),
            ),
            const SizedBox(height: 24),

            // Account Info Section
            FadeInAnimation(
              duration: const Duration(milliseconds: 400),
              child: _buildAccountInfoSection(context),
            ),
            const SizedBox(height: 24),

            // Logout Warning Section
            _buildLogoutWarning(context),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileHeader(BuildContext context, User user) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.blue.shade400,
            Colors.blueAccent.shade400,
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.2),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 3),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.2),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: CircleAvatar(
              radius: 40,
              backgroundColor: Colors.white,
              child: ClipOval(
                child: SvgPicture.network(
                  user.avatarUrl,
                  width: 70,
                  height: 70,
                  fit: BoxFit.cover,
                ),
              ),
            ),
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.fullName,
                  style: const TextStyle(
                    fontSize: 22,
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  user.email,
                  style: const TextStyle(
                    fontSize: 14,
                    color: Colors.white70,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'Patient',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPersonalInfoSection(BuildContext context, User user) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.person_outline, color: Colors.blue.shade600),
              const SizedBox(width: 10),
              const Text(
                'Personal Information',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildInfoRow(
            label: 'Full Name',
            value: user.fullName,
            icon: Icons.person,
            onCopy: () => _copyToClipboard(user.fullName, 'Full Name'),
          ),
          const SizedBox(height: 12),
          _buildInfoRow(
            label: 'Email Address',
            value: user.email,
            icon: Icons.email,
            onCopy: () => _copyToClipboard(user.email, 'Email Address'),
          ),
          const SizedBox(height: 12),
          _buildInfoRow(
            label: 'User ID',
            value: user.uid,
            icon: Icons.fingerprint,
            onCopy: () => _copyToClipboard(user.uid, 'User ID'),
          ),
        ],
      ),
    );
  }

  Widget _buildDoctorInfoSection(BuildContext context) {
    return Obx(() {
      final hasPhone = _doctorPhoneNumber.value != null && _doctorPhoneNumber.value!.isNotEmpty;
      return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.emergency, color: Colors.yellow.shade700),
              const SizedBox(width: 10),
              const Text(
                'Doctor Information',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          if (_isLoadingPhone.value)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: CircularProgressIndicator(),
              ),
            )
          else if (!hasPhone)
            Column(
              children: [
                const Text(
                  'No doctor phone number added yet.',
                  style: TextStyle(
                    color: Colors.grey,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.add_circle_outline),
                    label: const Text('Add Doctor Phone Number'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.yellow.shade800,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    onPressed: _showAddEditDoctorPhoneDialog,
                  ),
                ),
              ],
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildInfoRow(
                  label: 'Doctor Phone Number',
                  value: _doctorPhoneNumber.value!,
                  icon: Icons.phone,
                  color: Colors.green,
                  onCopy: () => _copyToClipboard(_doctorPhoneNumber.value!, 'Doctor Phone Number'),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.edit, size: 18),
                        label: const Text('Edit Phone'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        onPressed: _showAddEditDoctorPhoneDialog,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        icon: const Icon(Icons.phone, size: 18),
                        label: const Text('Call Doctor'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        onPressed: _callDoctor,
                      ),
                    ),
                  ],
                ),
              ],
            ),
        ],
      ),
    );
    });
  }

  Widget _buildHealthCheckSettings(BuildContext context) {

    return SizedBox(height: 0,);
    // return Container(
    //   padding: const EdgeInsets.all(20),
    //   decoration: BoxDecoration(
    //     color: Colors.white,
    //     borderRadius: BorderRadius.circular(16),
    //     boxShadow: [
    //       BoxShadow(
    //         color: Colors.black.withOpacity(0.05),
    //         blurRadius: 10,
    //         offset: const Offset(0, 4),
    //       ),
    //     ],
    //   ),
    //   child: Column(
    //     crossAxisAlignment: CrossAxisAlignment.start,
    //     children: [
    //       Row(
    //         children: [
    //           const Icon(Icons.health_and_safety, color: Colors.teal),
    //           const SizedBox(width: 10),
    //           const Text(
    //             'Health Check Settings',
    //             style: TextStyle(
    //               fontSize: 18,
    //               fontWeight: FontWeight.w600,
    //             ),
    //           ),
    //         ],
    //       ),
    //       const SizedBox(height: 16),
    //       SizedBox(
    //         width: double.infinity,
    //         child: ElevatedButton.icon(
    //           onPressed: () {
    //             Navigator.push(
    //               context,
    //               MaterialPageRoute(
    //                 builder: (context) => Scaffold(
    //                   appBar: AppBar(title: Text('Health Check Settings')),
    //                   body: HealthCheckSettingsWidget(),
    //                 ),
    //               ),
    //             );
    //           },
    //           style: ElevatedButton.styleFrom(
    //             backgroundColor: Colors.teal,
    //             foregroundColor: Colors.white,
    //             padding: const EdgeInsets.symmetric(vertical: 12),
    //             shape: RoundedRectangleBorder(
    //               borderRadius: BorderRadius.circular(12),
    //             ),
    //           ),
    //           icon: const Icon(Icons.settings),
    //           label: const Text('Configure Health Check Questions'),
    //         ),
    //       ),
    //     ],
    //   ),
    // );
  }

  Widget _buildAccountInfoSection(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.settings_outlined, color: Colors.blue.shade600),
              const SizedBox(width: 10),
              const Text(
                'Account Settings',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () {
                AppHaptics.light();
                _showEditProfileDialog(context);
              },
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.edit),
              label: const Text('Edit Profile Information'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBackendConnectionSection(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.07),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.dns_rounded, color: scheme.primary),
              const SizedBox(width: 10),
              const Text(
                'Server connection',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Use your machine\'s LAN IP and port (e.g. http://192.168.0.12:5005). Not localhost.',
            style: TextStyle(
              fontSize: 13,
              color: scheme.onSurfaceVariant,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _apiBaseUrlController,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'Backend base URL',
              hintText: 'http://192.168.1.5:5005',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _apiSecretController,
            obscureText: true,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'API secret (optional)',
              hintText: 'Matches server API_SECRET if set',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _openAiKeyController,
            obscureText: true,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'OpenAI API key (optional)',
              hintText: 'sk-... used for chat & diagnosis summaries',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Saved on this device. Sent to your server as X-OpenAI-Key for /chat and /diagnosis-report so the backend can call OpenAI without a server env key.',
            style: TextStyle(
              fontSize: 12,
              color: scheme.onSurfaceVariant,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _testingBackendConnection
                      ? null
                      : () async {
                          AppHaptics.light();
                          setState(() => _testingBackendConnection = true);
                          final svc = getIt<ApiBaseUrlService>();
                          final client = http.Client();
                          try {
                            final r = await svc.probeHealth(
                              client,
                              _apiBaseUrlController.text.trim(),
                              apiSecretOverride: _apiSecretController.text.trim(),
                            );
                            if (!mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(r.message),
                                backgroundColor:
                                    r.ok ? Colors.green.shade700 : Colors.red.shade800,
                              ),
                            );
                          } finally {
                            client.close();
                            if (mounted) {
                              setState(() => _testingBackendConnection = false);
                            }
                          }
                        },
                  icon: _testingBackendConnection
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.wifi_tethering_rounded, size: 18),
                  label: const Text('Test connection'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () async {
                    AppHaptics.medium();
                    final svc = getIt<ApiBaseUrlService>();
                    try {
                      await svc.setBaseUrl(_apiBaseUrlController.text.trim());
                      await svc.setApiSecret(
                        _apiSecretController.text.trim().isEmpty
                            ? null
                            : _apiSecretController.text.trim(),
                      );
                      await svc.setOpenAiApiKey(
                        _openAiKeyController.text.trim().isEmpty
                            ? null
                            : _openAiKeyController.text.trim(),
                      );
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Server settings saved.'),
                          backgroundColor: Colors.green,
                        ),
                      );
                    } on ArgumentError catch (e) {
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(e.message ?? 'Invalid URL'),
                          backgroundColor: Colors.red.shade800,
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.save_rounded, size: 18),
                  label: const Text('Save'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLogoutWarning(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.red.shade100),
      ),
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: Colors.red.shade400),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              "Logging out may cause you to miss important health notifications.",
              style: TextStyle(
                color: Colors.red.shade700,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
            ),
            onPressed: () {
              AppHaptics.light();
              showDialog(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('Confirm Logout'),
                  content: const Text('Are you sure you want to log out?'),
                  actions: [
                    TextButton(
                      onPressed: () {
                        AppHaptics.light();
                        Navigator.pop(context);
                      },
                      child: const Text('Cancel'),
                    ),
                    TextButton(
                      onPressed: () {
                        AppHaptics.medium();
                        Navigator.pop(context);
                        _authController.logout();
                      },
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.red,
                      ),
                      child: const Text('Logout'),
                    ),
                  ],
                ),
              );
            },
            child: const Text('Logout', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow({
    required String label,
    required String value,
    required IconData icon,
    Color color = Colors.blue,
    VoidCallback? onCopy,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey.shade600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (onCopy != null)
            IconButton(
              icon: Icon(Icons.copy, size: 18, color: Colors.grey.shade400),
              onPressed: onCopy,
              tooltip: 'Copy to clipboard',
            ),
        ],
      ),
    );
  }

  Future<void> _copyToClipboard(String text, String label) async {
    AppHaptics.light();
    try {
      await Clipboard.setData(ClipboardData(text: text));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$label copied to clipboard'),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to copy: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _showEditProfileDialog(BuildContext context) {
    AppHaptics.light();
    showDialog(
      context: context,
      builder: (context) => EditProfileDialog(
        user: _currentUser,
        onSave: (fullName, email, doctorPhone) {
          // Note: Profile update logic would go here
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Profile update functionality would be implemented here'),
              backgroundColor: Colors.blue,
            ),
          );
        },
      ),
    );
  }
}