import 'package:flutter/material.dart';
import '../core/api_client.dart';

class MasterDataScreen extends StatefulWidget {
  const MasterDataScreen({super.key});

  @override
  State<MasterDataScreen> createState() => _MasterDataScreenState();
}

class _MasterDataScreenState extends State<MasterDataScreen>
    with SingleTickerProviderStateMixin {
  final _apiClient = AdminApiClient();
  late final TabController _tabController;

  List<Map<String, dynamic>> _services = [];
  List<Map<String, dynamic>> _tariffs = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadAll();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _itemsOf(dynamic res) {
    if (res is Map && res['items'] is List) {
      return (res['items'] as List)
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }
    return [];
  }

  Future<void> _loadAll() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        _apiClient.get('/master-data/services?size=100'),
        _apiClient.get('/master-data/tariffs?size=100'),
      ]);
      setState(() {
        _services = _itemsOf(results[0]);
        _tariffs = _itemsOf(results[1]);
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  void _showCreateServiceDialog() {
    final nameController = TextEditingController();
    final codeController = TextEditingController();
    final priceController = TextEditingController(text: '0');
    final orgIdController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add Service'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameController, decoration: const InputDecoration(labelText: 'Service Name')),
            TextField(controller: codeController, decoration: const InputDecoration(labelText: 'Code')),
            TextField(
              controller: priceController,
              decoration: const InputDecoration(labelText: 'Default Price'),
              keyboardType: TextInputType.number,
            ),
            TextField(controller: orgIdController, decoration: const InputDecoration(labelText: 'Org ID')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              try {
                await _apiClient.post('/master-data/services', {
                  'name': nameController.text,
                  'code': codeController.text,
                  'default_price': double.tryParse(priceController.text) ?? 0,
                  'org_id': orgIdController.text,
                });
                if (!mounted) return;
                Navigator.pop(context);
                _loadAll();
              } catch (e) {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  void _showCreateTariffDialog() {
    final nameController = TextEditingController();
    final priceController = TextEditingController(text: '0');
    final serviceIdController = TextEditingController();
    final orgIdController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add Tariff Plan'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameController, decoration: const InputDecoration(labelText: 'Tariff Name')),
            TextField(
              controller: priceController,
              decoration: const InputDecoration(labelText: 'Price'),
              keyboardType: TextInputType.number,
            ),
            TextField(controller: serviceIdController, decoration: const InputDecoration(labelText: 'Service ID')),
            TextField(controller: orgIdController, decoration: const InputDecoration(labelText: 'Org ID')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              try {
                await _apiClient.post('/master-data/tariffs', {
                  'name': nameController.text,
                  'price': double.tryParse(priceController.text) ?? 0,
                  'service_id': serviceIdController.text,
                  'org_id': orgIdController.text,
                  'effective_from': DateTime.now().toIso8601String().substring(0, 10),
                });
                if (!mounted) return;
                Navigator.pop(context);
                _loadAll();
              } catch (e) {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Master Data'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Service Catalog'),
            Tab(text: 'Tariff Plans'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                ListView.builder(
                  itemCount: _services.length,
                  itemBuilder: (context, index) {
                    final service = _services[index];
                    return ListTile(
                      leading: const Icon(Icons.medical_services),
                      title: Text('${service['name'] ?? 'Service'}'),
                      subtitle: Text(
                        'Code: ${service['code'] ?? '—'} | Category: ${service['category'] ?? '—'}',
                      ),
                      trailing: Text('₹${service['default_price'] ?? 0}'),
                    );
                  },
                ),
                ListView.builder(
                  itemCount: _tariffs.length,
                  itemBuilder: (context, index) {
                    final tariff = _tariffs[index];
                    return ListTile(
                      leading: const Icon(Icons.price_change),
                      title: Text('${tariff['name'] ?? 'Tariff'}'),
                      subtitle: Text(
                        'Category: ${tariff['patient_category'] ?? '—'} | From: ${tariff['effective_from'] ?? '—'}',
                      ),
                      trailing: Text('₹${tariff['price'] ?? 0}'),
                    );
                  },
                ),
              ],
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _tabController.index == 0
            ? _showCreateServiceDialog()
            : _showCreateTariffDialog(),
        child: const Icon(Icons.add),
      ),
    );
  }
}
