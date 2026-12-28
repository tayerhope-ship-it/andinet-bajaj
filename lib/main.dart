import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

const String kWebAppUrl =
    'https://script.google.com/macros/s/AKfycbzVlfmOWcMbMyomSsasoQqHyIPGu0BSw-hsBCI7SW70uw7fm1yBsTwEdhIs0haMABVw/exec';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AndinetBajajApp());
}

class AndinetBajajApp extends StatelessWidget {
  const AndinetBajajApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'አንድነት ባጃጅ ማኅበር',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0F766E)),
        useMaterial3: true,
      ),
      home: const LoginScreen(),
    );
  }
}

class ApiService {
  static const String _cachePrefix = 'andinet_bajaj_cache_';

  static Future> callApi({
    required String action,
    Map<String, String>? params,
    bool useCacheOnFail = true,
  }) async {
    final uri = Uri.parse(kWebAppUrl).replace(
      queryParameters: {
        'action': action,
        ...?params,
      },
    );
    final cacheKey = '$_cachePrefix${uri.toString()}';
    final prefs = await SharedPreferences.getInstance();

    try {
      final res = await http.get(uri).timeout(const Duration(seconds: 20));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map<String, dynamic>) {
          await prefs.setString(cacheKey, res.body);
          return {...decoded, '_offline': false};
        }
      }
      throw Exception('HTTP ${res.statusCode}');
    } catch (e) {
      if (useCacheOnFail) {
        final cached = prefs.getString(cacheKey);
        if (cached != null) {
          final decoded = jsonDecode(cached);
          if (decoded is Map<String, dynamic>) {
            return {...decoded, '_offline': true};
          }
        }
      }
      return {
        'ok': false,
        'error': 'የኢንተርኔት ግንኙነት አልተሳካም: $e',
        '_offline': true,
      };
    }
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _phoneController = TextEditingController(text: '994341463');
  final _pinController = TextEditingController(text: '1234');
  bool _loading = false;
  String? _error;

  Future<void> _login() async {
    final phone = _phoneController.text.trim();
    final pin = _pinController.text.trim();
    if (phone.isEmpty || pin.isEmpty) {
      setState(() => _error = 'እባክዎ ስልክ እና PIN ያስገቡ');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    final result = await ApiService.callApi(
      action: 'login',
      params: {'phone': phone, 'pin': pin},
    );

    if (!mounted) return;
    setState(() => _loading = false);

    final ok = result['ok'] == true || result['status'] == 'active' || result['member'] != null;
    if (ok) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('session_phone', phone);
      await prefs.setString('session_data', jsonEncode(result));
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => HomeScreen(phone: phone, session: result),
        ),
      );
    } else {
      setState(() {
        _error = (result['error'] ?? result['message'] ?? 'መግቢያ አልተሳካም').toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('አንድነት ባጃጅ ማኅበር')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.electric_rickshaw, size: 64, color: Color(0xFF0F766E)),
            const SizedBox(height: 12),
            const Text(
              'የአባላት መግቢያ',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'ስልክ ቁጥር',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _pinController,
              keyboardType: TextInputType.number,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'PIN',
                border: OutlineInputBorder(),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: Colors.red)),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton(
                onPressed: _loading ? null : _login,
                child: _loading
                    ? const CircularProgressIndicator(strokeWidth: 2)
                    : const Text('ግባ'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class HomeScreen extends StatefulWidget {
  final String phone;
  final Map<String, dynamic> session;

  const HomeScreen({super.key, required this.phone, required this.session});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;
  bool _loading = true;
  bool _offline = false;
  Map<String, dynamic> _data = {};

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() => _loading = true);
    final res = await ApiService.callApi(
      action: 'dashboard',
      params: {'phone': widget.phone},
    );
    if (!mounted) return;
    setState(() {
      _data = res;
      _offline = res['_offline'] == true;
      _loading = false;
    });
  }

  List<dynamic> _listFor(String key) {
    final val = _data[key];
    if (val is List) return val;
    final inner = _data['data'];
    if (inner is Map<String, dynamic> && inner[key] is List) {
      return inner[key] as List;
    }
    return const [];
  }

  @override
  Widget build(BuildContext context) {
    final tabs = [
      _buildSection('ማስታወቂያዎች', _listFor('announcements')),
      _buildSection('ወረፋ (Queue)', _listFor('queue')),
      _buildSection('ክፍያዎች', _listFor('payments')),
      _buildSection('ባንክ ሂሳቦች', _listFor('bankAccounts')),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text('አንድነት ባጃጅ (${widget.phone})'),
        actions: [
          IconButton(
            onPressed: _loadAll,
            icon: const Icon(Icons.refresh),
            tooltip: 'አድስ',
          ),
          IconButton(
            onPressed: () async {
              final prefs = await SharedPreferences.getInstance();
              await prefs.remove('session_phone');
              await prefs.remove('session_data');
              if (!mounted) return;
              Navigator.of(context).pushReplacement(
                MaterialPageRoute(builder: (_) => const LoginScreen()),
              );
            },
            icon: const Icon(Icons.logout),
            tooltip: 'ውጣ',
          ),
        ],
      ),
      body: Column(
        children: [
          if (_offline)
            Container(
              width: double.infinity,
              color: Colors.amber.shade100,
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
              child: const Text(
                'ኦፍላይን ሁኔታ፡ የተቀመጠ መረጃ እየታየ ነው',
                textAlign: TextAlign.center,
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : tabs[_index],
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.campaign), label: 'ማስታወቂያ'),
          NavigationDestination(icon: Icon(Icons.queue), label: 'ወረፋ'),
          NavigationDestination(icon: Icon(Icons.payments), label: 'ክፍያ'),
          NavigationDestination(icon: Icon(Icons.account_balance), label: 'ባንክ'),
        ],
      ),
    );
  }

  Widget _buildSection(String title, List<dynamic> items) {
    if (items.isEmpty) {
      return Center(child: Text('$title — ምንም መረጃ አልተገኘም'));
    }
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: items.length,
      separatorBuilder: (_, __) => const Divider(),
      itemBuilder: (context, i) {
        final item = items[i];
        if (item is Map) {
          final entries = item.entries.map((e) => '${e.key}: ${e.value}').join(' • ');
          return ListTile(
            leading: CircleAvatar(child: Text('${i + 1}')),
            title: Text((item['title'] ?? item['name'] ?? item['status'] ?? 'መዝገብ ${i + 1}').toString()),
            subtitle: Text(entries),
          );
        }
        return ListTile(title: Text(item.toString()));
      },
    );
  }
}
