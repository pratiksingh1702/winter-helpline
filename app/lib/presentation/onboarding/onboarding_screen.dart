import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../application/auth_provider.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  String? _error;
  bool _signingIn = false;

  Future<void> _login() async {
    setState(() {
      _signingIn = true;
      _error = null;
    });
    try {
      await ref.read(authProvider.notifier).signIn(_emailCtrl.text, _passCtrl.text);
    } catch (e) {
      setState(() => _error = 'Sign-in failed. Check email/password.');
    } finally {
      if (mounted) setState(() => _signingIn = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Winter Helpline'),
        actions: [
          if (auth.isAuthenticated)
            TextButton.icon(
              onPressed: () => ref.read(authProvider.notifier).signOut(),
              icon: const Icon(Icons.logout),
              label: const Text('Sign Out'),
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                'Help someone stay warm tonight',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              const Text(
                'Connects people in winter distress to verified local NGOs and willing donors.',
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: () => context.go('/need-help'),
                icon: const Icon(Icons.sos),
                label: const Text('I need help (Guest — no login needed)'),
                style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => context.go('/offer-help'),
                icon: const Icon(Icons.volunteer_activism),
                label: const Text('I want to help / Donate items'),
                style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => context.go('/campaigns'),
                      icon: const Icon(Icons.campaign),
                      label: const Text('Campaigns'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => context.go('/ngos'),
                      icon: const Icon(Icons.verified_user),
                      label: const Text('NGO Transparency'),
                    ),
                  ),
                ],
              ),
              const Divider(height: 36),
              if (auth.isAuthenticated) ...[
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          auth.email != null ? 'Signed in as ${auth.email}' : 'Loading profile...',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        if (auth.groups.isNotEmpty) Text('Groups: ${auth.groups.join(", ")}'),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            ElevatedButton.icon(
                              onPressed: () => context.go('/ngo'),
                              icon: const Icon(Icons.apartment),
                              label: const Text('NGO Dashboard'),
                            ),
                            if (auth.isOperator)
                              ElevatedButton.icon(
                                onPressed: () => context.go('/operator'),
                                icon: const Icon(Icons.support_agent),
                                label: const Text('Operator Console'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ] else ...[
                Text('NGO / Operator / Donor Sign In', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 10),
                TextField(
                  controller: _emailCtrl,
                  decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _passCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Password', border: OutlineInputBorder()),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(_error!, style: const TextStyle(color: Colors.red)),
                ],
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: _signingIn ? null : _login,
                  child: _signingIn ? const CircularProgressIndicator() : const Text('Sign In'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
