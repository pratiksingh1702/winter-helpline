import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../application/auth_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../data/repositories/local_tickets_repository.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _lookupIdCtrl = TextEditingController();
  final _lookupTokenCtrl = TextEditingController();
  final _ticketsRepo = LocalTicketsRepository();

  String? _error;
  bool _signingIn = false;
  bool _showLookup = false;
  List<SavedGuestTicket> _recentTickets = [];

  @override
  void initState() {
    super.initState();
    _loadRecentTickets();
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _lookupIdCtrl.dispose();
    _lookupTokenCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadRecentTickets() async {
    final items = await _ticketsRepo.list();
    if (mounted) setState(() => _recentTickets = items);
  }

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

  void _openLookupTicket() {
    final id = _lookupIdCtrl.text.trim();
    final tok = _lookupTokenCtrl.text.trim();
    if (id.isEmpty || tok.isEmpty) return;
    context.go('/ticket/$id?token=${Uri.encodeComponent(tok)}');
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AppColors.needSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.night_shelter_rounded, color: AppColors.needPrimary, size: 20),
            ),
            const SizedBox(width: 10),
            const Text('Winter Helpline'),
          ],
        ),
        actions: [
          if (auth.isAuthenticated)
            TextButton.icon(
              onPressed: () => ref.read(authProvider.notifier).signOut(),
              icon: const Icon(Icons.logout, size: 18),
              label: const Text('Sign Out'),
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: RefreshIndicator(
            onRefresh: _loadRecentTickets,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                // Hero header
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [AppColors.navy, Color(0xFF1E3A5F)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          '10-MINUTE RESPONSE TARGET • NO LOGIN NEEDED',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Help someone stay warm tonight',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Choose whether you need urgent winter aid or want to donate blankets, food, or shelter.',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.85),
                          fontSize: 13,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Two clear primary role cards
                LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 460;
                    final needCard = _RoleActionCard(
                      title: 'I Need Help',
                      subtitle: 'Request blankets, shelter, or warm food in seconds by voice or text.',
                      ctaLabel: 'Request Help',
                      icon: Icons.sos_rounded,
                      accent: AppColors.needPrimary,
                      surface: AppColors.needSoft,
                      onTap: () => context.go('/need-help'),
                    );
                    final helpCard = _RoleActionCard(
                      title: 'I Want to Help',
                      subtitle: 'Donate blankets, warm clothes, food, or volunteer with a local NGO.',
                      ctaLabel: 'Offer Help',
                      icon: Icons.volunteer_activism_rounded,
                      accent: AppColors.helpPrimary,
                      surface: AppColors.helpSoft,
                      onTap: () => context.go('/offer-help'),
                    );
                    if (wide) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: needCard),
                          const SizedBox(width: 12),
                          Expanded(child: helpCard),
                        ],
                      );
                    }
                    return Column(
                      children: [
                        needCard,
                        const SizedBox(height: 12),
                        helpCard,
                      ],
                    );
                  },
                ),

                const SizedBox(height: 20),

                // Active Request Tracking Section
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Track Your Request',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    TextButton.icon(
                      onPressed: () => setState(() => _showLookup = !_showLookup),
                      icon: Icon(_showLookup ? Icons.close : Icons.search, size: 16),
                      label: Text(_showLookup ? 'Hide' : 'Enter ID'),
                    ),
                  ],
                ),
                if (_showLookup) ...[
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            controller: _lookupIdCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Ticket ID',
                              hintText: 'e.g. 01MA...',
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _lookupTokenCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Tracking Token',
                              hintText: 'Provided when you submitted',
                            ),
                          ),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            onPressed: _openLookupTicket,
                            icon: const Icon(Icons.my_location_rounded),
                            label: const Text('Track on Map'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],

                if (_recentTickets.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.infoSoft,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(Icons.location_searching_rounded, color: AppColors.info),
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Text(
                              'No recent requests on this device. Once you submit a request, live map tracking will appear right here.',
                              style: TextStyle(fontSize: 13, color: AppColors.slate),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  ..._recentTickets.map(
                    (t) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Card(
                        child: ListTile(
                          leading: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppColors.needSoft,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(Icons.pin_drop_rounded, color: AppColors.needPrimary),
                          ),
                          title: Text(
                            t.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                          ),
                          subtitle: Text(
                            'ID: ${t.ticketId.length > 10 ? '${t.ticketId.substring(0, 10)}…' : t.ticketId}',
                            style: const TextStyle(fontSize: 12, color: AppColors.muted),
                          ),
                          trailing: FilledButton.tonal(
                            onPressed: () => context.go(
                              '/ticket/${t.ticketId}?token=${Uri.encodeComponent(t.token)}',
                            ),
                            child: const Text('Track Live'),
                          ),
                          onTap: () => context.go(
                            '/ticket/${t.ticketId}?token=${Uri.encodeComponent(t.token)}',
                          ),
                        ),
                      ),
                    ),
                  ),

                const SizedBox(height: 16),

                // Community links
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => context.go('/campaigns'),
                        icon: const Icon(Icons.campaign_rounded),
                        label: const Text('Campaigns'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => context.go('/ngos'),
                        icon: const Icon(Icons.verified_user_rounded),
                        label: const Text('NGO Transparency'),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                // Staff / NGO Sign In — cleanly separated
                if (auth.isAuthenticated)
                  Card(
                    color: AppColors.ngoSoft,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.verified_rounded, color: AppColors.ngoPrimary),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  auth.email != null ? 'Signed in as ${auth.email}' : 'Loading profile...',
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                            ],
                          ),
                          if (auth.groups.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Role: ${auth.groups.join(", ")}',
                              style: const TextStyle(fontSize: 12, color: AppColors.slate),
                            ),
                          ],
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              FilledButton.icon(
                                onPressed: () => context.go('/ngo'),
                                icon: const Icon(Icons.apartment_rounded),
                                label: const Text('NGO Dashboard'),
                                style: FilledButton.styleFrom(backgroundColor: AppColors.ngoPrimary),
                              ),
                              if (auth.isOperator)
                                FilledButton.icon(
                                  onPressed: () => context.go('/operator'),
                                  icon: const Icon(Icons.support_agent_rounded),
                                  label: const Text('Operator Console'),
                                  style: FilledButton.styleFrom(backgroundColor: AppColors.navy),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  Card(
                    child: ExpansionTile(
                      leading: const Icon(Icons.admin_panel_settings_outlined, color: AppColors.slate),
                      title: const Text(
                        'NGO & Operator Sign In',
                        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                      ),
                      subtitle: const Text(
                        'For verified partner NGOs and helpline operators',
                        style: TextStyle(fontSize: 12, color: AppColors.muted),
                      ),
                      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      children: [
                        TextField(
                          controller: _emailCtrl,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(labelText: 'Email'),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _passCtrl,
                          obscureText: true,
                          decoration: const InputDecoration(labelText: 'Password'),
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 8),
                          Text(_error!, style: const TextStyle(color: AppColors.danger, fontSize: 13)),
                        ],
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: _signingIn ? null : _login,
                            style: FilledButton.styleFrom(backgroundColor: AppColors.navy),
                            child: _signingIn
                                ? const SizedBox(
                                    height: 18,
                                    width: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                  )
                                : const Text('Sign In'),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RoleActionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String ctaLabel;
  final IconData icon;
  final Color accent;
  final Color surface;
  final VoidCallback onTap;

  const _RoleActionCard({
    required this.title,
    required this.subtitle,
    required this.ctaLabel,
    required this.icon,
    required this.accent,
    required this.surface,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: accent.withValues(alpha: 0.3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: accent, size: 28),
              ),
              const SizedBox(height: 14),
              Text(
                title,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.slate,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      ctaLabel,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 16),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
