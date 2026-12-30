import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/api.dart';
import 'core/i18n.dart';
import 'core/state.dart';
import 'core/theme.dart';
import 'core/ui.dart';
import 'features/booking.dart';
import 'features/cards.dart';
import 'features/find.dart';
import 'features/help.dart';
import 'features/home.dart';
import 'features/manage.dart';
import 'features/onboarding.dart';
import 'features/volunteer.dart';
import 'features/yatras.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting();
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getString('device') == null) await prefs.setString('device', newId());
  await Notices.init();
  // If a screen ever fails, say so instead of showing a blank page.
  ErrorWidget.builder = (_) => Material(color: C.ivory, child: Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(t('This page could not be shown. Please go back and try again.'), textAlign: TextAlign.center))));
  runApp(ProviderScope(overrides: [prefsProvider.overrideWithValue(prefs)], child: const SevaApp()));
}

final routerProvider = Provider<GoRouter>((ref) {
  GoRoute r(String p, Widget Function(GoRouterState s) f) => GoRoute(path: p, builder: (_, s) => f(s));
  String id(GoRouterState s) => s.pathParameters['id']!;
  return GoRouter(initialLocation: ref.read(settingsProvider).onboarded ? '/' : '/welcome', routes: [
    r('/', (_) => const HomeShell()), r('/welcome', (_) => const OnboardingPage()), r('/login', (_) => const LoginPage()),
    r('/yatras', (_) => Screen(t('Yatras'), const YatrasTab())), r('/yatra/:id', (s) => YatraPage(id(s))), r('/book/:id', (s) => BookPage(id(s))), r('/booking/:id', (s) => BookingPage(id(s))), r('/pay/:id', (s) => PayPage(id(s))), r('/bookings', (_) => const BookingsPage()),
    r('/card', (_) => Screen(t('My card'), const CardsTab())), r('/train', (_) => const FindTrain()), r('/bus', (_) => const FindBus()), r('/hotel', (_) => const FindHotel()), r('/family-status', (_) => const FamilyStatus()),
    r('/sos', (_) => const SosPage()), r('/help', (_) => const HelpPage()), r('/faq', (_) => const FaqPage()), r('/tickets', (_) => const TicketsPage()), r('/lost-found', (_) => const LostFoundPage()), r('/gallery', (_) => const GalleryPage()), r('/checklist', (_) => const ChecklistPage()), r('/feedback/:id', (s) => FeedbackPage(id(s))), r('/family', (_) => const FamilyPage()), r('/privacy', (_) => const PrivacyPage()),
    r('/find-bookings', (_) => const FindBookings()), r('/emergencies', (_) => const EmergenciesPage()), r('/control', (_) => const ControlPage()), r('/announce', (_) => const AnnouncePage()),
  ]);
});

class SevaApp extends ConsumerWidget {
  const SevaApp({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    return MaterialApp.router(
      title: 'Shree Seva Samiti',
      debugShowCheckedModeBanner: false,
      theme: appTheme(senior: s.senior),
      locale: Locale(s.lang),
      supportedLocales: const [Locale('en'), Locale('hi'), Locale('gu')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: ref.watch(routerProvider),
      builder: (c, child) {
        final m = MediaQuery.of(c);
        return AnnotatedRegion<SystemUiOverlayStyle>(value: SystemUiOverlayStyle.dark, child: MediaQuery(data: m.copyWith(textScaler: TextScaler.linear(seniorScale(m.textScaler.scale(1), s.senior)), disableAnimations: s.senior || m.disableAnimations), child: _LanguageScope(lang: s.lang, child: child!)));
      },
    );
  }
}

/// Rebuilds every open page when the language changes, so nothing keeps the old words.
class _LanguageScope extends StatefulWidget {
  const _LanguageScope({required this.lang, required this.child});
  final String lang;
  final Widget child;
  @override
  State<_LanguageScope> createState() => _LanguageScopeState();
}

class _LanguageScopeState extends State<_LanguageScope> {
  @override
  void didUpdateWidget(_LanguageScope old) {
    super.didUpdateWidget(old);
    if (old.lang == widget.lang) return;
    void all(Element e) {
      e.markNeedsBuild();
      e.visitChildren(all);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? (context as Element).visitChildren(all) : null);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});
  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int tab = 0;
  final _shown = <String>{};

  @override
  void initState() {
    super.initState();
    // New messages appear as phone notifications while the app is open.
    ref.listenManual(dataProvider('/my/notices'), (a, b) {
      final now = ((b.value?.data as List?) ?? const []).cast<Json>().where((n) => n['read_at'] == null);
      if (a?.value != null) {
        for (final n in now.where((n) => !_shown.contains(n['id']))) {
          Notices.show(tr(n, 'title'), tr(n, 'body'), urgent: n['priority'] == 'urgent' || n['priority'] == 'emergency');
        }
      }
      _shown.addAll(now.map((n) => '${n['id']}'));
    });
    ref.listenManual(dataProvider(packPath), (_, b) {
      final d = b.value;
      if (d != null && !d.stale) ref.read(dbProvider).loadServerMarks((d.data['recorded'] as List).cast<Json>());
    }, onError: (_, _) {});
  }

  @override
  Widget build(BuildContext context) {
    final ses = ref.watch(sessionProvider);
    if (ses.isLoading && !ses.hasValue) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final s = ses.value ?? const Session(), me = s.me;
    final books = s.role == Role.yatri ? ((ref.watch(dataProvider('/my/bookings')).value?.data as List?) ?? const []).cast<Json>() : const <Json>[];
    final live = books.where((b) => b['yatra_status'] == 'in_progress' && !const {'cancelled', 'waiting_list'}.contains(b['status'])).firstOrNull;
    final tabs = switch (s.role) {
      Role.volunteer => [('Duty', Icons.volunteer_activism_outlined, const DutyTab() as Widget), if (s.can('attendance.create')) ...[('Scan', Icons.qr_code_scanner_rounded, const ScanTab()), ('People', Icons.groups_outlined, const PeopleTab())], ('Updates', Icons.notifications_none_rounded, const NoticesTab()), ('Profile', Icons.person_outline_rounded, const ProfileTab())],
      Role.management => [('Home', Icons.home_outlined, const ManageHome() as Widget), if (s.can('booking.view') || s.can('passenger.view')) ('Search', Icons.search_rounded, const SearchTab()), ('Approvals', Icons.task_alt_rounded, const ApprovalsTab()), ('Updates', Icons.notifications_none_rounded, const NoticesTab()), ('Profile', Icons.person_outline_rounded, const ProfileTab())],
      _ => [('Home', Icons.home_outlined, const YatriHome() as Widget), live == null ? ('Yatras', Icons.temple_hindu_outlined, const YatrasTab()) : ('Plan', Icons.calendar_today_outlined, PlanTab(live['yatra_id'])), ('My card', Icons.badge_outlined, const CardsTab()), ('Updates', Icons.notifications_none_rounded, const NoticesTab()), ('Profile', Icons.person_outline_rounded, const ProfileTab())],
    };
    final i = tab.clamp(0, tabs.length - 1), unread = me == null ? 0 : ((ref.watch(dataProvider('/my/notices')).value?.data as List?) ?? const []).where((n) => n['read_at'] == null).length;
    return PopScope(
        canPop: i == 0,
        onPopInvokedWithResult: (done, _) { if (!done) setState(() => tab = 0); },
        child: Scaffold(
          appBar: AppBar(titleSpacing: 12, title: Row(children: [Image.asset('assets/logo-flat.png', width: 38), const SizedBox(width: 10), Expanded(child: Text(orgName(), overflow: TextOverflow.ellipsis))]), actions: [if (s.role == Role.yatri && live != null) IconButton(tooltip: t('Emergency help'), icon: const Icon(Icons.sos_rounded, color: C.error, size: 30), onPressed: () => context.push('/sos'))]),
          body: Column(children: [const DemoStrip(), Expanded(child: KeyedSubtree(key: ValueKey('${me?['id']}-${tabs[i].$1}'), child: tabs[i].$3))]),
          bottomNavigationBar: NavigationBar(selectedIndex: i, onDestinationSelected: (v) => setState(() => tab = v), destinations: [for (final x in tabs) NavigationDestination(icon: x.$1 == 'Updates' && unread > 0 ? Badge(label: Text('$unread'), child: Icon(x.$2)) : Icon(x.$2), label: t(x.$1))]),
        ));
  }
}
