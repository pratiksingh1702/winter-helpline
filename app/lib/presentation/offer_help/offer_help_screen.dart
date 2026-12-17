import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../application/auth_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/models.dart';
import '../common_widgets/widgets.dart';

class OfferHelpScreen extends ConsumerStatefulWidget {
  const OfferHelpScreen({super.key});

  @override
  ConsumerState<OfferHelpScreen> createState() => _OfferHelpScreenState();
}

class _OfferHelpScreenState extends ConsumerState<OfferHelpScreen> {
  String _itemType = 'BLANKET';
  final _qtyCtrl = TextEditingController(text: '5');
  final _locCtrl = TextEditingController(text: 'Sarabha Nagar, Ludhiana');
  final _contactCtrl = TextEditingController();
  List<OfferItem> _myOffers = [];
  String? _msg;
  bool _isError = false;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_loadMine);
  }

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _locCtrl.dispose();
    _contactCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadMine() async {
    if (!ref.read(authProvider).isAuthenticated) return;
    try {
      final resp = await ref.read(dioProvider).get('/v1/offers/mine');
      final list = (resp.data['offers'] as List).map((e) => OfferItem.fromJson(Map<String, dynamic>.from(e))).toList();
      if (mounted) setState(() => _myOffers = list);
    } catch (_) {}
  }

  Future<void> _submit() async {
    if (!ref.read(authProvider).isAuthenticated) {
      setState(() {
        _isError = true;
        _msg = 'Please sign in on the home screen to submit and track offers.';
      });
      return;
    }
    setState(() {
      _submitting = true;
      _msg = null;
      _isError = false;
    });
    try {
      final resp = await ref.read(dioProvider).post('/v1/offers', data: {
        'item_type': _itemType,
        'quantity': int.tryParse(_qtyCtrl.text) ?? 1,
        'location_text': _locCtrl.text.trim(),
        'donor_contact': _contactCtrl.text.trim(),
      });
      setState(() {
        _isError = false;
        _msg = 'Offer submitted! Routed to nearest verified NGO (${resp.data['notified_ngo_id'] ?? 'pending'}).';
      });
      await _loadMine();
    } catch (e) {
      setState(() {
        _isError = true;
        _msg = 'Failed: $e';
      });
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Offer Help / Donate'),
        leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => context.go('/')),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.helpSoft,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.helpPrimary.withValues(alpha: 0.25)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.volunteer_activism_rounded, color: AppColors.helpPrimary, size: 28),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Verified NGO Routing • Privacy Protected',
                            style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.navy),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Donations are routed through verified NGOs. Donor and recipient contacts are never shared directly.',
                            style: TextStyle(fontSize: 12, color: AppColors.slate),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DropdownButtonFormField<String>(
                        initialValue: _itemType,
                        items: const [
                          DropdownMenuItem(value: 'BLANKET', child: Text('Blankets')),
                          DropdownMenuItem(value: 'FOOD', child: Text('Hot Food / Rations')),
                          DropdownMenuItem(value: 'CLOTHING', child: Text('Warm Clothing')),
                          DropdownMenuItem(value: 'HEATING_FUEL', child: Text('Heating Fuel')),
                        ],
                        onChanged: (v) => setState(() => _itemType = v ?? 'BLANKET'),
                        decoration: const InputDecoration(labelText: 'Item Type'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _qtyCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Quantity'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _locCtrl,
                        decoration: const InputDecoration(labelText: 'Pickup Area'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _contactCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Your Contact (visible only to accepting NGO)',
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: _submitting ? null : _submit,
                        icon: _submitting
                            ? const SizedBox(
                                height: 18,
                                width: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.check_circle_outline_rounded),
                        label: Text(_submitting ? 'Submitting...' : 'Submit Offer'),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.helpPrimary,
                          padding: const EdgeInsets.symmetric(vertical: 15),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_msg != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _isError ? AppColors.dangerSoft : AppColors.successSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _msg!,
                    style: TextStyle(
                      color: _isError ? AppColors.danger : AppColors.success,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Text(
                'My Offers',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              if (!auth.isAuthenticated)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(14),
                    child: Text(
                      'Sign in on the home screen under "NGO & Operator Sign In" to view your submitted offers.',
                      style: TextStyle(fontSize: 13, color: AppColors.slate),
                    ),
                  ),
                )
              else if (_myOffers.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(14),
                    child: Text(
                      'No offers submitted yet.',
                      style: TextStyle(fontSize: 13, color: AppColors.slate),
                    ),
                  ),
                )
              else
                ..._myOffers.map(
                  (o) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Card(
                      child: ListTile(
                        leading: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppColors.helpSoft,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.inventory_2_outlined, color: AppColors.helpPrimary),
                        ),
                        title: Text('${o.quantity}x ${o.itemType}', style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(o.locationText),
                        trailing: StatusChip(status: o.status),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
