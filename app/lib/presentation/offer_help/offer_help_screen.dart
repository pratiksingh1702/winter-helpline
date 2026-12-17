import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../application/auth_provider.dart';
import '../../data/models/models.dart';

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

  @override
  void initState() {
    super.initState();
    Future.microtask(_loadMine);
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
      setState(() => _msg = 'Please sign in on the home screen to submit and track offers.');
      return;
    }
    try {
      final resp = await ref.read(dioProvider).post('/v1/offers', data: {
        'item_type': _itemType,
        'quantity': int.tryParse(_qtyCtrl.text) ?? 1,
        'location_text': _locCtrl.text.trim(),
        'donor_contact': _contactCtrl.text.trim(),
      });
      setState(() => _msg = 'Offer submitted! Routed to nearest verified NGO (${resp.data['notified_ngo_id'] ?? 'pending'}).');
      await _loadMine();
    } catch (e) {
      setState(() => _msg = 'Failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Offer Help / Donate'),
        leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => context.go('/')),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const Text('Donations are routed through verified NGOs. Donor and recipient contacts are never shared directly.'),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: _itemType,
                items: const [
                  DropdownMenuItem(value: 'BLANKET', child: Text('Blankets')),
                  DropdownMenuItem(value: 'FOOD', child: Text('Hot Food / Rations')),
                  DropdownMenuItem(value: 'CLOTHING', child: Text('Warm Clothing')),
                  DropdownMenuItem(value: 'HEATING_FUEL', child: Text('Heating Fuel')),
                ],
                onChanged: (v) => setState(() => _itemType = v ?? 'BLANKET'),
                decoration: const InputDecoration(labelText: 'Item Type', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 10),
              TextField(controller: _qtyCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Quantity', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(controller: _locCtrl, decoration: const InputDecoration(labelText: 'Pickup Area', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(controller: _contactCtrl, decoration: const InputDecoration(labelText: 'Your Contact (visible only to accepting NGO)', border: OutlineInputBorder())),
              const SizedBox(height: 14),
              FilledButton(onPressed: _submit, child: const Text('Submit Offer')),
              if (_msg != null) ...[const SizedBox(height: 10), Text(_msg!)],
              const Divider(height: 30),
              Text('My Offers', style: Theme.of(context).textTheme.titleMedium),
              ..._myOffers.map((o) => ListTile(
                    title: Text('${o.quantity}x ${o.itemType}'),
                    subtitle: Text(o.locationText),
                    trailing: Chip(label: Text(o.status)),
                  )),
            ],
          ),
        ),
      ),
    );
  }
}
