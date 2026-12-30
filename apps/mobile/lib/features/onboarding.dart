import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../core/api.dart';
import '../core/i18n.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';

const languages = {'gu': 'ગુજરાતી', 'hi': 'हिन्दी', 'en': 'English'};

class LanguagePicker extends ConsumerWidget {
  const LanguagePicker({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cur = ref.watch(settingsProvider).lang;
    return Column(children: [
      for (final e in languages.entries)
        Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Material(
                color: cur == e.key ? const Color(0xFFFBE0CB) : Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: cur == e.key ? C.saffron : C.line, width: cur == e.key ? 2 : 1)),
                clipBehavior: Clip.antiAlias,
                child: ListTile(minTileHeight: 62, title: Text(e.value, style: Theme.of(context).textTheme.titleLarge), trailing: cur == e.key ? const Icon(Icons.check_circle_rounded, color: C.saffronInk) : null, selected: cur == e.key, selectedColor: C.text, onTap: () => ref.read(settingsProvider.notifier).set(lang: e.key)))),
    ]);
  }
}

class OnboardingPage extends ConsumerStatefulWidget {
  const OnboardingPage({super.key});
  @override
  ConsumerState<OnboardingPage> createState() => _OnboardingState();
}

class _OnboardingState extends ConsumerState<OnboardingPage> {
  int step = 0;
  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider), n = ref.read(settingsProvider.notifier), tt = Theme.of(context).textTheme;
    final pages = [
      [Text(t('Choose your language'), style: tt.headlineSmall), const LanguagePicker()],
      [
        Text(t('Would you like larger letters?'), style: tt.headlineSmall),
        BigButton(Icons.text_fields_rounded, t('Normal size'), () => n.set(senior: false), sub: t('More on each screen'), color: s.senior ? null : const Color(0xFFFBE0CB)),
        BigButton(Icons.elderly_rounded, t('Senior Citizen Mode'), () => n.set(senior: true), sub: t('Large letters, simple home, read aloud'), color: s.senior ? const Color(0xFFFBE0CB) : null),
        Text(t('You can change this any time in Profile.'), style: const TextStyle(color: C.muted)),
      ],
      [
        Text(t('Your privacy'), style: tt.headlineSmall),
        for (final (i, a, b) in [(Icons.lock_outline_rounded, 'Your details stay private', 'Only you and authorised staff can see your booking.'), (Icons.notifications_none_rounded, 'Notifications', 'For bus, train and emergency messages. We ask before turning them on.'), (Icons.photo_camera_outlined, 'Camera', 'To take your photo, and for volunteers to scan Yatri cards.'), (Icons.location_off_outlined, 'No location tracking', 'This app does not follow where you go.')])
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(i, color: C.maroon), const SizedBox(width: 14), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t(a), style: tt.titleMedium), Text(t(b), style: const TextStyle(color: C.muted))]))]),
      ],
    ];
    return Scaffold(
        body: SafeArea(
            child: Column(children: [
      Expanded(child: ListView(padding: const EdgeInsets.all(24), children: [
        Center(child: Image.asset('assets/logo-flat.png', width: 110, semanticLabel: 'Shree Seva Samiti')),
        const SizedBox(height: 10),
        Center(child: Text(orgName(), style: tt.titleLarge!.copyWith(color: C.maroon))),
        const SizedBox(height: 28),
        for (final w in pages[step]) Padding(padding: const EdgeInsets.only(bottom: 16), child: w),
      ])),
      Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
          child: Row(children: [
            if (step > 0) Padding(padding: const EdgeInsets.only(right: 12), child: OutlinedButton(onPressed: () => setState(() => step--), child: Text(t('Back')))),
            Expanded(
                child: FilledButton(
                    onPressed: () async {
                      if (step < 2) return setState(() => step++);
                      await Notices.ask();
                      await n.set(onboarded: true);
                      if (context.mounted) context.go('/login');
                    },
                    child: Text(step < 2 ? t('Continue') : t('I understand')))),
          ])),
    ])));
  }
}

String orgName() => const {'gu': 'શ્રી સેવા સમિતિ', 'hi': 'श्री सेवा समिति'}[currentLang] ?? 'Shree Seva Samiti';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});
  @override
  ConsumerState<LoginPage> createState() => _LoginState();
}

class _LoginState extends ConsumerState<LoginPage> {
  final phone = TextEditingController(), otp = TextEditingController();
  bool busy = false;
  /// Shown only when the server uses the ordinary demo code. A server on the internet has its own code.
  String? get hint => (ref.watch(dataProvider('/health')).value?.data as Json?)?['code_hint'] as String?;
  Future<void> go({String? key}) async {
    final code = otp.text.length == 6 ? otp.text : key == null ? '' : ref.read(dataProvider('/health')).value?.data['code_hint'] as String? ?? '';
    if (code.length != 6) return snack(context, t('Enter the 6 digit code'), bad: true);
    setState(() => busy = true);
    final ok = await act(context, () => ref.read(sessionProvider.notifier).signIn(key: key, phone: key == null ? phone.text : null, otp: code));
    if (!mounted) return;
    setState(() => busy = false);
    if (ok) context.go('/');
  }

  Future<void> server() async {
    final v = await askText(context, t('Server address'), 'http://192.168.1.10:8787', t('Save'), type: TextInputType.url, initial: ref.read(settingsProvider).server);
    if (v == null) return;
    final u = Uri.tryParse(v.startsWith('http') ? v : 'http://$v');
    if (u == null || u.host.isEmpty) {
      if (mounted) snack(context, t('Enter an address like http://192.168.1.10:8787'), bad: true);
      return;
    }
    await ref.read(settingsProvider.notifier).set(server: '${u.scheme}://${u.host}:${u.hasPort ? u.port : (u.scheme == 'https' ? 443 : 8787)}');
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Scaffold(
        body: SafeArea(
            top: false,
            child: ListView(padding: EdgeInsets.zero, children: [
              Container(color: C.deep, padding: EdgeInsets.fromLTRB(24, MediaQuery.paddingOf(context).top + 24, 24, 26), child: Column(children: [Image.asset('assets/logo-embossed.png', width: 128, semanticLabel: 'Shree Seva Samiti'), const SizedBox(height: 12), Text(orgName(), style: tt.headlineSmall!.copyWith(color: Colors.white))])),
              const DemoStrip(),
              Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (!isDemoBuild)
                      Text(t('Login is not set up yet'), style: tt.titleLarge)
                    else ...[
                      Text(t('Log in with your mobile number'), style: tt.titleLarge),
                      const SizedBox(height: 14),
                      TextField(controller: phone, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: t('Mobile number'), hintText: '00000 10060')),
                      const SizedBox(height: 12),
                      TextField(controller: otp, keyboardType: TextInputType.number, maxLength: 6, decoration: InputDecoration(labelText: t('6 digit code'), helperText: hint == null ? null : t('Demo code: 123456'), counterText: '')),
                      const SizedBox(height: 14),
                      FilledButton(onPressed: busy ? null : go, child: Text(t('Log in'))),
                      const SizedBox(height: 26),
                      Text(t('Or try a demo person'), style: tt.titleLarge),
                      const SizedBox(height: 10),
                      Data('/demo/accounts', (_, d) {
                        final l = (d as List).cast<Json>();
                        Widget group(String h, bool staff) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                              Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(h, style: const TextStyle(color: C.muted, fontWeight: FontWeight.w600))),
                              for (final a in l.where((a) => a['staff'] == staff)) Padding(padding: const EdgeInsets.only(bottom: 8), child: BigButton(staff ? Icons.badge_outlined : Icons.person_outline_rounded, staff ? t('${a['role']}') : '${a['name']}', busy ? null : () => go(key: a['key']), sub: staff ? null : t(const {'yatri': 'Yatri', 'family_owner': 'Family of six', 'senior_yatri': 'Senior yatri'}[a['key']] ?? 'Yatri'))),
                            ]);
                        return Column(children: [group(t('Yatris'), false), group(t('Seva team'), true)]);
                      }),
                      TextButton.icon(onPressed: server, icon: const Icon(Icons.dns_outlined), label: Text('${t('Server address')}: ${ref.watch(settingsProvider).server}')),
                    ],
                    OutlinedButton(onPressed: () => context.go('/'), child: Text(t('Look around without logging in'))),
                  ])),
            ])));
  }
}
