import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/providers.dart';
import '../data/settings.dart';
import '../services/backup_service.dart';
import '../services/inbox.dart';
import '../services/scheduled_backup.dart';
import '../theme/app_theme.dart';
import '../ui/exit_sheet.dart';
import '../ui/nav_bar.dart';
import '../ui/tour.dart';
import 'accounts_screen.dart';
import 'budgets_screen.dart';
import 'categories_screen.dart';
import 'goals_screen.dart';
import 'history_screen.dart';
import 'home_screen.dart';
import 'insight_screen.dart';
import 'money_screen.dart';
import 'notifications_screen.dart';
import 'people_screen.dart';
import 'report_screen.dart';
import 'tour_screen.dart';
import 'settings_screen.dart';
import 'transaction_form.dart';

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  /// Tests switch this off so the walkthrough does not cover the screen.
  static bool autoTour = true;

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  // Pages: [Insights, Home, Money, People, Insights, Home] so swiping never hits an end;
  // when a swipe settles on a copy at either end we jump to the real page.
  final _pc = PageController(initialPage: 1);
  int _index = 0;
  String _version = '';

  @override
  void initState() {
    super.initState();
    // Subscribe once now so Accounts, History and the rest open with their data already loaded.
    ref.listenManual(allAccountsProvider, (_, __) {});
    ref.listenManual(allCategoriesProvider, (_, __) {});
    ref.listenManual(partiesProvider, (_, __) {});
    ref.listenManual(budgetsProvider, (_, __) {});
    ref.listenManual(goalsProvider, (_, __) {});
    ref.listenManual(goalEntriesProvider, (_, __) {});
    ref.listenManual(balancesProvider, (_, __) {});
    ref.listenManual(partyBalancesProvider, (_, __) {});
    PackageInfo.fromPlatform().then((i) {
      if (mounted) setState(() => _version = 'Version ${i.version} (${i.buildNumber})');
    }, onError: (_) {});
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      // Weekly automatic copy of your data, kept on the phone.
      final s = ref.read(settingsProvider);
      final now = DateTime.now().millisecondsSinceEpoch;
      if (HomeShell.autoTour && s.autoBackup && ScheduledBackup.isDue(BackupPlan(freq: s.backupFreq, hour: s.backupHour, minute: s.backupMinute, weekday: s.backupWeekday, day: s.backupDay), s.lastAutoBackupMs)) {
        final txs = await ref.read(dbProvider).select(ref.read(dbProvider).transactions).get();
        if (txs.isNotEmpty) {
          final f = await BackupService.autoBackup(ref.read(dbProvider));
          if (f != null && mounted) {
            ref.read(settingsProvider.notifier).update((x) => x.copyWith(lastAutoBackupMs: now));
            final p = ref.read(prefsProvider);
            if (p != null) await Inbox.add(p, type: 'backup', title: 'Backup saved', body: 'A copy of your data was saved on this phone.');
          }
        }
      }
      // Anything worth telling you: last week's summary and loans that are due.
      final prefs = ref.read(prefsProvider);
      if (HomeShell.autoTour && prefs != null) await InboxJobs.run(ref.read(dbProvider), prefs);
      if (HomeShell.autoTour && !s.tourDone && s.onboarded && mounted) {
        await Future<void>.delayed(const Duration(milliseconds: 600));
        if (mounted) _runTour('full');
      }
    });
  }

  /// Menu > App tour: pick the complete tour or one feature.
  Future<void> _openTourPage() async {
    final id = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => const TourScreen()));
    if (id != null && mounted) await _runTour(id);
  }

  /// Which screen the tour has opened on top of the tabs (so it is not opened twice).
  String? _tourScreen;

  Future<void> _closeDrawerIfOpen() async {
    final st = _scaffoldKey.currentState;
    if (st != null && st.isDrawerOpen) {
      st.closeDrawer();
      await Future<void>.delayed(const Duration(milliseconds: 420));
    }
  }

  Future<Rect?> _drawerTile(String title) async {
    await _leaveScreens();
    final st = _scaffoldKey.currentState;
    if (st != null && !st.isDrawerOpen) {
      st.openDrawer();
      await Future<void>.delayed(const Duration(milliseconds: 650));
    }
    return TourTargets.measure(TourTargets.drawer(title));
  }

  /// Back to the tabs: closes anything the tour opened.
  Future<void> _leaveScreens() async {
    if (_tourScreen != null) {
      Navigator.of(context).popUntil((r) => r.isFirst);
      _tourScreen = null;
      await Future<void>.delayed(const Duration(milliseconds: 450));
    }
  }

  Future<void> _toTab(int tab) async {
    await _closeDrawerIfOpen();
    await _leaveScreens();
    if (_index != tab) {
      _go(tab);
      await Future<void>.delayed(const Duration(milliseconds: 650));
    }
  }

  /// A step lit up on a tab.
  TourStep _tabStep(IconData icon, String title, String body, int tab, {GlobalKey? key, bool round = false, bool swipe = false}) => TourStep(
        icon: icon,
        title: title,
        body: body,
        round: round,
        swipe: swipe,
        prepare: () async {
          await _toTab(tab);
          return key == null ? null : TourTargets.measure(key);
        },
      );

  /// A step lit up on a menu entry.
  TourStep _menuStep(IconData icon, String title, String body, String tile) => TourStep(icon: icon, title: title, body: body, prepare: () => _drawerTile(tile));

  /// A step lit up on a real screen the tour opens ([id] stops it opening twice in a row).
  TourStep _screenStep(IconData icon, String title, String body, String id, Widget Function() page, GlobalKey key, {bool round = false}) => TourStep(
        icon: icon,
        title: title,
        body: body,
        round: round,
        prepare: () async {
          await _closeDrawerIfOpen();
          if (_tourScreen != id) {
            if (_tourScreen != null) {
              // Let the old screen finish leaving first, so two screens never share a key.
              Navigator.of(context).popUntil((r) => r.isFirst);
              await Future<void>.delayed(const Duration(milliseconds: 500));
            }
            if (!mounted) return null;
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => page()));
            _tourScreen = id;
            await Future<void>.delayed(const Duration(milliseconds: 950));
          }
          return TourTargets.measure(key);
        },
      );

  /// A plain explanation card.
  TourStep _noteStep(IconData icon, String title, String body) => TourStep(
        icon: icon,
        title: title,
        body: body,
        prepare: () async {
          await _closeDrawerIfOpen();
          await _leaveScreens();
          return null;
        },
      );

  List<TourStep> _stepsFor(String id) {
    Widget form() => const TransactionFormScreen(autofocus: false);
    Widget loanForm() => const TransactionFormScreen(initialKind: 3, autofocus: false);

    final add = <TourStep>[
      _tabStep(Icons.add_rounded, 'Add a transaction', 'Tap the big + to record an expense, income, a transfer between accounts, or a loan.', 0, key: TourTargets.add, round: true),
      _screenStep(Icons.swap_vert_rounded, 'Pick the type', 'Expense is red, Income green, Transfer blue and Loan purple. The whole form takes on that colour.', 'form', form, TourTargets.formType),
      _screenStep(Icons.category_rounded, 'Pick a category', 'Four across, two rows, then swipe sideways for more. Press and hold one, then drag it to a new place. The ones you use most come first.', 'form', form, TourTargets.formCategories),
      _screenStep(Icons.account_balance_wallet_rounded, 'Choose the account', 'Tap the account the money moves through. For a transfer, also pick where it goes. The account you used last is already selected.', 'form', form, TourTargets.formAccounts),
      _screenStep(Icons.tune_rounded, 'Add details', 'Open this for a note of any length, a place, a receipt photo and the date. For loans you can set a due date.', 'form', form, TourTargets.formDetails),
      _screenStep(Icons.check_circle_rounded, 'Save it', 'Tap FINISH to save. Later, tap or swipe any transaction to Edit, Repeat or Delete it, and tap Undo if you delete by mistake.', 'form', form, TourTargets.formSave),
    ];
    final tabs = <TourStep>[
      _tabStep(Icons.swipe_rounded, 'Four tabs, one swipe', 'Tap a tab at the bottom, or just swipe the screen left and right. It loops round and round with no end.', 0, key: TourTargets.nav, swipe: true),
      _tabStep(Icons.home_rounded, 'Home', 'Your balance card, the monthly donut, your total budget, a recap of this month and your latest transactions.', 0, key: TourTargets.nav),
      _tabStep(Icons.account_balance_wallet_rounded, 'Money', 'Every month at a glance. Pick the year, then the month. Days open and close, and View all opens everything at once.', 1, key: TourTargets.nav),
      _tabStep(Icons.people_alt_rounded, 'People', 'Everyone you lend to or borrow from, with what they owe you and what you owe them.', 2, key: TourTargets.nav),
      _tabStep(Icons.insights_rounded, 'Insights', 'Charts of your income and spending over time. Tap a category to see its transactions.', 3, key: TourTargets.nav),
    ];
    final privacy = <TourStep>[
      _tabStep(Icons.lock_open_rounded, 'Hide your numbers', 'This lock hides every amount in the app with ****. Tap it again to show them. It is on the History and People cards too.', 0, key: TourTargets.lock, round: true),
      _menuStep(Icons.fingerprint_rounded, 'Passcode and fingerprint', 'In Settings you can set a passcode or fingerprint lock, so only you can open the app.', 'Settings'),
    ];
    final accounts = <TourStep>[
      _menuStep(Icons.account_balance_wallet_rounded, 'Accounts', 'Cash, bank, wallets and cards live here.', 'Accounts'),
      _screenStep(Icons.touch_app_rounded, 'Your accounts', 'Tap an account to edit it or deactivate it. Accounts are never deleted, so your history stays correct.', 'accounts', () => const AccountsScreen(), TourTargets.accountsFirst),
      _screenStep(Icons.add_circle_rounded, 'Add an account', 'A new account asks for an opening balance. When you edit one, the box shows its current balance, and your history is adjusted for you.', 'accounts', () => const AccountsScreen(), TourTargets.accountsAdd),
    ];
    final categories = <TourStep>[
      _menuStep(Icons.category_rounded, 'Categories', 'Active and deactivated categories sit in their own sections.', 'Categories'),
      _screenStep(Icons.grid_view_rounded, 'List or grid', 'Switch between a list and a grid with this button.', 'categories', () => const CategoriesScreen(), TourTargets.catsToggle, round: true),
      _screenStep(Icons.drag_indicator_rounded, 'Reorder and edit', 'Press and hold a category, then drag it to change the order. Tap it to change its photo, colour or icon, or to deactivate it.', 'categories', () => const CategoriesScreen(), TourTargets.catsFirst),
      _screenStep(Icons.add_circle_rounded, 'Add a category', 'Give it a photo or an icon, a colour and a name. Pick Expense or Income first.', 'categories', () => const CategoriesScreen(), TourTargets.catsAdd),
    ];
    final budgets = <TourStep>[
      TourStep(
        icon: Icons.savings_rounded,
        title: 'Total budget',
        body: 'This card adds up all your monthly limits. Tap it to see each budget. Tap one to jump to it on the Budget page.',
        prepare: () async {
          await _toTab(0);
          return TourTargets.measure(TourTargets.budgetCard);
        },
      ),
      _menuStep(Icons.donut_small_rounded, 'The Budget page', 'Set a monthly limit for each category here.', 'Budget'),
      _screenStep(Icons.calendar_month_rounded, 'Year and month', 'Pick the year, then the month, to see or set budgets for any period.', 'budget', () => const BudgetsScreen(), TourTargets.budgetChips),
      _screenStep(Icons.copy_all_rounded, 'Copy last month', 'One tap copies last month\'s limits into this month for categories that have none yet.', 'budget', () => const BudgetsScreen(), TourTargets.budgetCopy, round: true),
      _screenStep(Icons.water_drop_rounded, 'Your budgets', 'Budgets that are set fill up like liquid as you spend. Press and hold to reorder. Green up to 50%, yellow to 75%, orange to 95%, then red, with a notification at 80% and 100%.', 'budget', () => const BudgetsScreen(), TourTargets.budgetFirst),
    ];
    final people = <TourStep>[
      _tabStep(Icons.people_alt_rounded, 'Money with people', 'What people owe you and what you owe, lent and received. Use the year and month chips to look at any period.', 2, key: TourTargets.peopleCard),
      _tabStep(Icons.person_add_alt_1_rounded, 'Add a person', 'Tap ADD PERSON. Give a photo or icon, a name, age, gender and how they are related to you. People are deactivated, never deleted.', 2, key: TourTargets.peopleAdd),
      _screenStep(Icons.handshake_rounded, 'Lend and borrow', 'To record a loan, choose Loan here, then Loan given or Loan received, and pick the person. Set a due date to get a reminder that morning.', 'loanform', loanForm, TourTargets.formType),
    ];
    final goals = <TourStep>[
      _menuStep(Icons.flag_rounded, 'Savings goals', 'Set a target and a date, then add money as you save.', 'Savings goals'),
      _screenStep(Icons.add_circle_rounded, 'Add a goal', 'Tap ADD GOAL. The bar fills up and cheers you on as you add money.', 'goals', () => const GoalsScreen(), TourTargets.goalsAdd),
    ];
    final reports = <TourStep>[
      _menuStep(Icons.history_rounded, 'History', 'Every transaction ever, grouped by year, month and day.', 'History'),
      _screenStep(Icons.filter_alt_rounded, 'Filter it', 'Show everything or just expenses, income, transfers or loans, then narrow by account or category.', 'history', () => const HistoryScreen(), TourTargets.historyFilters),
      _screenStep(Icons.lock_open_rounded, 'Hide amounts here too', 'The lock on this card hides the totals, the same as everywhere else.', 'history', () => const HistoryScreen(), TourTargets.historyLock, round: true),
      _menuStep(Icons.picture_as_pdf_rounded, 'Reports', 'Create a PDF report for any period.', 'Reports'),
      _screenStep(Icons.date_range_rounded, 'Pick a period', 'Today, a month, a year, all time or your own dates. Then choose what to include.', 'report', () => const ReportScreen(), TourTargets.reportPeriod),
      _screenStep(Icons.picture_as_pdf_rounded, 'Create the PDF', 'It is made on your phone and never uploaded. Open it in the app, save it, or share it.', 'report', () => const ReportScreen(), TourTargets.reportCreate),
    ];
    final backup = <TourStep>[
      _menuStep(Icons.cloud_done_rounded, 'Backups', 'Settings has everything about backing up and restoring.', 'Settings'),
      _screenStep(Icons.history_toggle_off_rounded, 'Automatic backup', 'Switch it on and tap Backup schedule to choose daily, weekly or monthly, and the time. A monthly backup on the 31st runs on the last day of shorter months, so none is skipped. You can also share a copy to Drive or WhatsApp.', 'settings', () => const SettingsScreen(), TourTargets.settingsBackup),
      _screenStep(Icons.alarm_rounded, 'Reminders', 'The daily expense reminder and Remind me later live here.', 'settings', () => const SettingsScreen(), TourTargets.settingsReminders),
    ];
    final notifications = <TourStep>[
      _tabStep(Icons.notifications_rounded, 'The bell', 'Budget alerts, last week\'s summary, loans that are due and other useful notes appear here. The red number is how many you have not read.', 0, key: TourTargets.bell, round: true),
    ];
    const welcome = TourStep(
      icon: Icons.waving_hand_rounded,
      title: 'Welcome to Hysab Barabar',
      body: 'A private money tracker. Everything stays on this phone: no account, no internet, no ads. Let me show you around.',
    );
    final done = _noteStep(Icons.celebration_rounded, 'You are all set', 'Start by adding an account or two, then log your first expense. Replay any part of this tour from the menu, under App tour.');

    return switch (id) {
      'add' => add,
      'tabs' => tabs,
      'privacy' => privacy,
      'accounts' => accounts,
      'categories' => categories,
      'budgets' => budgets,
      'people' => people,
      'goals' => goals,
      'reports' => reports,
      'backup' => backup,
      'notifications' => notifications,
      _ => [welcome, ...add, ...tabs, ...privacy, ...accounts, ...categories, ...budgets, ...people, ...goals, ...reports, ...backup, ...notifications, done],
    };
  }

  /// Runs a tour ([id] 'full' or one feature). Finishing the complete tour marks it as seen.
  Future<void> _runTour(String id) async {
    if (_index != 0) _go(0);
    await Future<void>.delayed(const Duration(milliseconds: 450));
    if (!mounted) return;
    final steps = [..._stepsFor(id)];
    if (id != 'full') {
      steps.add(_noteStep(Icons.check_circle_rounded, 'That is it', 'Pick another feature any time from the menu, under App tour.'));
    }
    await showAppTour(context, steps: steps);
    if (!mounted) return;
    if (_scaffoldKey.currentState?.isDrawerOpen ?? false) _scaffoldKey.currentState?.closeDrawer();
    Navigator.of(context).popUntil((r) => r.isFirst);
    _tourScreen = null;
    if (_index != 0) _go(0);
    if (id == 'full') ref.read(settingsProvider.notifier).update((x) => x.copyWith(tourDone: true));
  }

  // Tabs: 0 Home, 1 Money, 2 People, 3 Insights
  void _menu() => _scaffoldKey.currentState?.openDrawer();
  void _go(int i) {
    if (i == _index) return;
    HapticFeedback.selectionClick();
    final current = _pc.hasClients ? (_pc.page ?? (_index + 1.0)).round() : _index + 1;
    if ((current - (i + 1)).abs() <= 1) {
      _pc.animateToPage(i + 1, duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);
    } else {
      _pc.jumpToPage(i + 1);
    }
    setState(() => _index = i);
  }

  void _push(Widget page) {
    Navigator.of(context).pop(); // close drawer
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    Widget home(bool primary) => HomeScreen(onMenu: _menu, onOpenMoney: () => _go(1), onOpenInsight: () => _go(3), tourKeys: primary);
    final pages = <Widget>[
      home(true),
      MoneyScreen(onMenu: _menu),
      PeopleScreen(onMenu: _menu, tourKeys: true),
      InsightScreen(onMenu: _menu),
    ];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || TourTargets.running) return;
        final st = _scaffoldKey.currentState;
        if (st != null && st.isDrawerOpen) {
          st.closeDrawer();
          return;
        }
        if (await showExitSheet(context)) {
          SystemNavigator.pop();
        }
      },
      child: Scaffold(
      key: _scaffoldKey,
      extendBody: true, // pages scroll behind the floating bar
      drawer: _buildDrawer(context),
      drawerScrimColor: Colors.black54,
      body: NotificationListener<ScrollEndNotification>(
        onNotification: (n) {
          if (n.metrics.axis != Axis.horizontal || !_pc.hasClients) return false;
          final p = _pc.page;
          if (p == null || p != p.roundToDouble()) return false;
          if (p == 0 || p == 5) {
            final target = p == 0 ? 4 : 1;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (_pc.hasClients && _pc.page == p) _pc.jumpToPage(target);
            });
          }
          return false;
        },
        child: PageView(
          controller: _pc,
          onPageChanged: (p) {
            final tab = (p - 1) % 4;
            if (tab != _index) {
              HapticFeedback.selectionClick();
              setState(() => _index = tab);
            }
          },
          children: [
            _KeepAlive(child: pages[3]),
            _KeepAlive(child: pages[0]),
            _KeepAlive(child: pages[1]),
            _KeepAlive(child: pages[2]),
            _KeepAlive(child: pages[3]),
            _KeepAlive(child: home(false)),
          ],
        ),
      ),
      bottomNavigationBar: KeyedSubtree(
        key: TourTargets.nav,
        child: FloatingNavBar(
        index: _index,
        onChanged: _go,
        onAdd: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TransactionFormScreen())),
        destinations: const [
          NavDestination(Icons.home_outlined, Icons.home_rounded, 'Home'),
          NavDestination(Icons.account_balance_wallet_outlined, Icons.account_balance_wallet_rounded, 'Money'),
          NavDestination(Icons.people_alt_outlined, Icons.people_alt_rounded, 'People'),
          NavDestination(Icons.insights_outlined, Icons.insights_rounded, 'Insights'),
        ],
      )),
    ));
  }

  Widget _buildDrawer(BuildContext context) {
    final s = ref.watch(settingsProvider);
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;

    final items = <(IconData, String, Color, Widget)>[
      (Icons.account_balance_wallet_rounded, 'Accounts', AppColors.teal, const AccountsScreen()),
      (Icons.category_rounded, 'Categories', AppColors.peach, const CategoriesScreen()),
      (Icons.donut_small_rounded, 'Budget', const Color(0xFF7FB8E6), const BudgetsScreen()),
      (Icons.flag_rounded, 'Savings goals', AppColors.income, const GoalsScreen()),
      (Icons.history_rounded, 'History', AppColors.periwinkle, const HistoryScreen()),
      (Icons.picture_as_pdf_rounded, 'Reports', AppColors.expense, const ReportScreen()),
      (Icons.notifications_active_rounded, 'Notifications', AppColors.peach, const NotificationsScreen()),
      (Icons.settings_rounded, 'Settings', const Color(0xFF8FA3B5), const SettingsScreen()),
      (Icons.info_rounded, 'About', AppColors.income, const AboutScreen()),
    ];

    return Drawer(
      backgroundColor: scheme.surface,
      width: 312,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.horizontal(right: Radius.circular(34))),
      child: Column(
        children: [
          InkWell(
            onTap: () => _push(const ProfileScreen()),
            child: Container(
              width: double.infinity,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.only(bottomRight: Radius.circular(34)),
                gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: dark ? AppColors.headerDark : AppColors.headerLight),
              ),
              child: Stack(
                children: [
                  Positioned(right: -50, top: -70, child: Container(width: 200, height: 200, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.12)))),
                  Positioned(left: -60, bottom: -80, child: Container(width: 170, height: 170, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.08)))),
                  Padding(
                    padding: EdgeInsets.fromLTRB(22, MediaQuery.paddingOf(context).top + 14, 22, 14),
                    child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white.withValues(alpha: 0.7), width: 2)),
                        child: ProfileAvatar(path: s.avatarPath, name: s.name, size: 52),
                      ).animate().scale(duration: 450.ms, curve: Curves.easeOutBack),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(s.name.isEmpty ? 'Hysab Barabar' : s.name,
                                    style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis)
                                .animate()
                                .fadeIn(delay: 120.ms)
                                .slideX(begin: -0.1),
                            const SizedBox(height: 2),
                            const Text('View profile', style: TextStyle(color: Colors.white70, fontSize: 13)).animate().fadeIn(delay: 180.ms),
                          ],
                        ),
                      ),
                    ],
                  ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
              physics: const ClampingScrollPhysics(),
              children: [
                for (var i = 0; i < items.length; i++)
                  KeyedSubtree(
                    key: TourTargets.drawer(items[i].$2),
                    child: _DrawerTile(icon: items[i].$1, title: items[i].$2, color: items[i].$3, onTap: () => _push(items[i].$4)),
                  )
                      .animate()
                      .fadeIn(delay: (140 + 45 * i).ms, duration: 280.ms)
                      .slideX(begin: -0.18, delay: (140 + 45 * i).ms, duration: 320.ms, curve: Curves.easeOutCubic),
                _DrawerTile(
                  icon: Icons.tour_rounded,
                  title: 'App tour',
                  color: AppColors.teal,
                  onTap: () {
                    Navigator.of(context).pop();
                    _openTourPage();
                  },
                )
                    .animate()
                    .fadeIn(delay: (140 + 45 * items.length).ms, duration: 280.ms)
                    .slideX(begin: -0.18, delay: (140 + 45 * items.length).ms, duration: 320.ms, curve: Curves.easeOutCubic),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(22, 2, 22, MediaQuery.paddingOf(context).bottom + 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
            Row(
              children: [
                Icon(Icons.lock_outline_rounded, size: 14, color: scheme.onSurfaceVariant),
                const SizedBox(width: 6),
                Text('Your data stays on this phone', style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
            if (_version.isNotEmpty) Padding(padding: const EdgeInsets.only(left: 20, top: 1), child: Text(_version, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant))),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DrawerTile extends StatelessWidget {
  const _DrawerTile({required this.icon, required this.title, required this.color, required this.onTap});
  final IconData icon;
  final String title;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 1),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(color: color.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(15)),
                  child: Icon(icon, color: color, size: 21),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}


/// Keeps a tab alive while you swipe away, so its scroll position and filters stay.
class _KeepAlive extends StatefulWidget {
  const _KeepAlive({required this.child});
  final Widget child;

  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
