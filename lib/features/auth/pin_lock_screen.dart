import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../providers/app_preferences_provider.dart';
import '../../theme/design_tokens.dart';
import '../host/host_profile.dart';

class PinLockScreen extends ConsumerStatefulWidget {
  const PinLockScreen({super.key});

  @override
  ConsumerState<PinLockScreen> createState() => _PinLockScreenState();
}

class _PinLockScreenState extends ConsumerState<PinLockScreen> {
  final _pinCtrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _pinCtrl.dispose();
    super.dispose();
  }

  void _verify() {
    final host = ref.read(hostProfileProvider);
    if (_pinCtrl.text.trim() == host.pin) {
      context.go('/home');
    } else {
      setState(() => _error = 'Incorrect PIN');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isTelugu = ref.watch(appPreferencesProvider).isTelugu;
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.lock_outline,
                  size: 48,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  isTelugu ? 'యాప్ PIN నమోదు చేయండి' : 'Enter App PIN',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: AppSpacing.lg),
                TextField(
                  controller: _pinCtrl,
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  obscureText: true,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 24, letterSpacing: 8),
                  decoration: InputDecoration(
                    errorText: _error,
                    hintText: '••••',
                  ),
                  onSubmitted: (_) => _verify(),
                ),
                const SizedBox(height: AppSpacing.md),
                ElevatedButton(
                  onPressed: _verify,
                  child: Text(isTelugu ? 'తెరవండి' : 'Unlock'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
