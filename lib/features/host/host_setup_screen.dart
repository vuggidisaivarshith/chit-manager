import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../providers/app_preferences_provider.dart';
import '../../theme/design_tokens.dart';
import 'host_profile.dart';

class HostSetupScreen extends ConsumerStatefulWidget {
  const HostSetupScreen({super.key});

  @override
  ConsumerState<HostSetupScreen> createState() => _HostSetupScreenState();
}

class _HostSetupScreenState extends ConsumerState<HostSetupScreen> {
  final _businessCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _mobileCtrl = TextEditingController();
  final _villageCtrl = TextEditingController();
  final _districtCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();

  @override
  void dispose() {
    _businessCtrl.dispose();
    _nameCtrl.dispose();
    _mobileCtrl.dispose();
    _villageCtrl.dispose();
    _districtCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_nameCtrl.text.trim().isEmpty || _mobileCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter Host Name and Mobile')),
      );
      return;
    }

    await ref.read(hostProfileProvider.notifier).saveProfile(
          businessName: _businessCtrl.text.trim().isEmpty
              ? '${_nameCtrl.text.trim()} Chits'
              : _businessCtrl.text,
          hostName: _nameCtrl.text,
          mobile: _mobileCtrl.text,
          village: _villageCtrl.text,
          district: _districtCtrl.text,
          pin: _pinCtrl.text.trim(),
        );

    if (mounted) {
      context.go('/home');
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(appPreferencesProvider);
    final isTelugu = prefs.isTelugu;

    return Scaffold(
      appBar: AppBar(
        title: Text(isTelugu ? 'నిర్వాహకుడి వివరాలు' : 'Host Setup'),
        actions: [
          TextButton(
            onPressed: () =>
                ref.read(appPreferencesProvider.notifier).toggleLanguage(),
            child: Text(
              isTelugu ? 'EN' : 'తెలుగు',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Text(
            isTelugu
                ? 'ఆఫ్‌లైన్ చిట్టీల నిర్వహణను ప్రారంభించండి'
                : 'Set up your offline Chit Manager',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            isTelugu
                ? 'ఇంటర్నెట్ అవసరం లేదు. మీ ఫోన్‌లోనే సురక్షితంగా సేవ్ అవుతుంది.'
                : 'No internet or login required. All data stays on your device.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.xl),
          TextField(
            controller: _businessCtrl,
            decoration: InputDecoration(
              labelText: isTelugu
                  ? 'వ్యాపార పేరు (ఐచ్ఛికం)'
                  : 'Business Name (Optional)',
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _nameCtrl,
            decoration: InputDecoration(
              labelText: isTelugu ? 'నిర్వాహకుడి పేరు *' : 'Host Name *',
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _mobileCtrl,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(
              labelText: isTelugu ? 'మొబైల్ నంబర్ *' : 'Mobile Number *',
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _villageCtrl,
                  decoration: InputDecoration(
                    labelText: isTelugu ? 'గ్రామం' : 'Village',
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: TextField(
                  controller: _districtCtrl,
                  decoration: InputDecoration(
                    labelText: isTelugu ? 'జిల్లా' : 'District',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _pinCtrl,
            keyboardType: TextInputType.number,
            maxLength: 4,
            obscureText: true,
            decoration: InputDecoration(
              labelText: isTelugu
                  ? 'యాప్ లాక్ PIN (4 అంకెలు, ఐచ్ఛికం)'
                  : 'App Lock PIN (4 digits, Optional)',
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          ElevatedButton(
            onPressed: _submit,
            child: Text(isTelugu ? 'ప్రారంభించండి' : 'Complete Setup'),
          ),
        ],
      ),
    );
  }
}
