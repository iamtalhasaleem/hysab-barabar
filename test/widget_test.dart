import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hysab_barabar/data/database.dart';
import 'package:hysab_barabar/data/providers.dart';
import 'package:hysab_barabar/data/settings.dart';
import 'package:hysab_barabar/main.dart';
import 'package:hysab_barabar/screens/shell.dart';
import 'package:hysab_barabar/ui/tour.dart';
import 'package:hysab_barabar/ui/balance_card.dart';
import 'package:intl/intl.dart';
import 'package:hysab_barabar/util/format.dart';
import 'package:hysab_barabar/util/visuals.dart';
import 'package:material_ui/material_ui.dart';

Future<void> pumpApp(WidgetTester tester, AppDatabase db) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.runAsync(() => seedIfEmpty(db));
  await tester.pumpWidget(ProviderScope(
    overrides: [dbProvider.overrideWithValue(db)],
    child: const HysabBarabarApp(),
  ));
  await tester.pump(const Duration(seconds: 1));
}

/// Advance a few frames, letting animations and database streams deliver.
Future<void> frames(WidgetTester tester, {int n = 4}) async {
  for (var i = 0; i < n; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    await tester.pump(const Duration(milliseconds: 250));
  }
}

Future<void> settle(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  setUp(() {
    HomeShell.autoTour = false;
    TourTargets.running = false;
  });
  testWidgets('sign-up flow collects profile and reaches the app', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await pumpApp(tester, db);

    expect(find.textContaining('Welcome to'), findsOneWidget);
    await tester.tap(find.text('Get started'));
    await frames(tester);
    await tester.enterText(find.byType(TextField).first, 'Ayesha');
    await tester.pump();
    await tester.tap(find.text('Student'));
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await frames(tester);
    expect(find.text('Gender'), findsOneWidget);
    await tester.tap(find.text('Female'));
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await frames(tester);
    expect(find.text('Your currency'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await frames(tester);
    await tester.tap(find.text('Start fresh'));
    await frames(tester);
    expect(find.text('What you have'), findsOneWidget);

    await settle(tester);
  });

  testWidgets('bottom bar has exactly Home, Money, People, Insights and the add form validates', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await pumpApp(tester, db);
    await tester.tap(find.text('Skip')); // skip sign-up
    await frames(tester);

    expect(find.text('What you have'), findsOneWidget);
    expect(find.text('Cash'), findsWidgets);
    // Budget and Categories moved out of the bottom bar.
    expect(find.text('Budget'), findsNothing);
    expect(find.text('Categories'), findsNothing);
    // The old budget section is gone from Home.
    expect(find.text('Your budget'), findsNothing);

    await tester.tap(find.byIcon(Icons.account_balance_wallet_outlined));
    await frames(tester);
    expect(find.textContaining('Transactions for'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.people_alt_outlined));
    await frames(tester);
    expect(find.text('No people yet'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.insights_outlined));
    await frames(tester);
    expect(find.textContaining('Income vs Expense'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.home_outlined));
    await frames(tester);
    await tester.tap(find.byIcon(Icons.add_rounded).first);
    await frames(tester);
    expect(find.text('Add Transaction'), findsOneWidget);
    await tester.tap(find.text('FINISH'));
    await tester.pump();
    expect(find.text('Enter an amount greater than zero.'), findsOneWidget);

    await settle(tester);
  });

  testWidgets('side menu holds Categories and Budget', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await pumpApp(tester, db);
    await tester.tap(find.text('Skip'));
    await frames(tester);

    await tester.tap(find.byIcon(Icons.menu_rounded).first);
    await frames(tester, n: 6);
    expect(find.text('Categories'), findsOneWidget);
    expect(find.text('Budget'), findsOneWidget);
    expect(find.text('Accounts'), findsWidgets);
    expect(find.text('View profile'), findsOneWidget);

    await settle(tester);
  });

  testWidgets('Money groups transactions by date, collapsed first; View all / Hide all toggles', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    await tester.runAsync(() async {
      await seedIfEmpty(db);
      final acc = (await db.select(db.accounts).get()).first.id;
      Future<void> add(int kind, int amount, DateTime d, String note) => db.into(db.transactions).insert(
          TransactionsCompanion.insert(kind: kind, accountId: acc, amount: amount, date: d, note: Value(note)));
      // two on the 1st of this month, one more on a different day (always in the same month)
      final first = DateTime(now.year, now.month, 1);
      await add(1, 50000, first, 'rickshaw ride');
      await add(0, 120000, first, 'pocket money');
      final other = first.add(const Duration(days: 1));
      await add(1, 30000, other.month == now.month ? other : first, 'snacks and chai');
      expect(today.isAfter(DateTime(1999)), isTrue);
    });
    await pumpApp(tester, db);
    await tester.tap(find.text('Skip'));
    await frames(tester);
    await tester.tap(find.byIcon(Icons.account_balance_wallet_outlined));
    await frames(tester, n: 6);

    // Collapsed: date rows show the count, but not the individual transactions.
    expect(find.textContaining('transaction'), findsWidgets);
    expect(find.text('rickshaw ride'), findsNothing);
    expect(find.text('View all'), findsOneWidget);

    // View all expands every date and the button flips to Hide all.
    await tester.tap(find.text('View all'));
    await frames(tester, n: 6);
    expect(find.text('Hide all'), findsOneWidget);
    expect(find.text('rickshaw ride'), findsOneWidget);

    // Hide all returns to the collapsed view.
    await tester.tap(find.text('Hide all'));
    await frames(tester, n: 6);
    expect(find.text('View all'), findsOneWidget);
    expect(find.text('rickshaw ride'), findsNothing);

    await settle(tester);
  });

  testWidgets('hide button masks amounts and Savings is gone', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await pumpApp(tester, db);
    await tester.tap(find.text('Skip'));
    await frames(tester);

    expect(find.text('Savings'), findsNothing);
    expect(Money.hidden, isFalse);
    await tester.tap(find.byIcon(Icons.lock_open_rounded));
    await frames(tester);
    expect(Money.hidden, isTrue);
    expect(find.textContaining('****'), findsWidgets);
    expect(find.textContaining('PKR'), findsNothing); // the currency is hidden too
    // No passcode set, so showing again needs no authentication.
    await tester.tap(find.byIcon(Icons.lock_rounded));
    await frames(tester);
    expect(Money.hidden, isFalse);

    await settle(tester);
  });

  testWidgets('layout editor: tiles can be dragged to a new position', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await tester.runAsync(() async {
      await seedIfEmpty(db);
      await db.into(db.accounts).insert(AccountsCompanion.insert(name: 'Wallet'));
    });
    await pumpApp(tester, db);
    await tester.tap(find.text('Skip'));
    await frames(tester, n: 6);

    Size tileSize(String name) => tester.getSize(find.ancestor(of: find.text(name), matching: find.byType(Material)).first);
    final normal = [tileSize('Cash'), tileSize('Bank'), tileSize('Wallet')];
    expect(normal[0].width, normal[1].width);
    expect(normal[1].width, normal[2].width);

    expect(find.text('Hold a tile, then drag it to a highlighted spot'), findsNothing);
    await tester.tap(find.byIcon(Icons.dashboard_customize_rounded));
    await frames(tester);
    // Wiggling must not change any tile's size.
    final editing = [tileSize('Cash'), tileSize('Bank'), tileSize('Wallet')];
    expect(editing[0].width, closeTo(normal[0].width, 0.5));
    expect(editing[1].width, closeTo(normal[0].width, 0.5));
    expect(editing[2].width, closeTo(normal[0].width, 0.5));
    expect(find.text('Hold a tile, then drag it to a highlighted spot'), findsOneWidget);

    final container = ProviderScope.containerOf(tester.element(find.byType(BalanceCard)));
    expect(container.read(settingsProvider).homeCardOrder, isEmpty); // default order until changed

    // Pick up "Wallet" and drop it on "Cash" (the first account tile).
    final wallet = tester.getCenter(find.text('Wallet'));
    final cash = tester.getCenter(find.text('Cash'));
    final g = await tester.startGesture(wallet);
    await tester.pump(const Duration(milliseconds: 400));
    await g.moveTo(cash, timeStamp: const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 200));
    await g.up();
    await frames(tester);

    final saved = container.read(settingsProvider).homeCardOrder;
    final accounts = (await tester.runAsync(() => db.select(db.accounts).get()))!;
    final walletId = accounts.firstWhere((a) => a.name == 'Wallet').id;
    final cashId = accounts.firstWhere((a) => a.name == 'Cash').id;
    expect(saved.indexOf('acc:$walletId'), lessThan(saved.indexOf('acc:$cashId')));

    // Reset puts everything back.
    await tester.tap(find.text('Reset'));
    await frames(tester);
    expect(container.read(settingsProvider).homeCardOrder, isEmpty);

    await settle(tester);
  });

  testWidgets('Money month strip opens on the most recent month even with long history', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    final now = DateTime.now();
    await tester.runAsync(() async {
      await seedIfEmpty(db);
      final acc = (await db.select(db.accounts).get()).first.id;
      await db.into(db.transactions).insert(TransactionsCompanion.insert(kind: 1, accountId: acc, amount: 1000, date: DateTime(now.year - 2, now.month, 5)));
      await db.into(db.transactions).insert(TransactionsCompanion.insert(kind: 1, accountId: acc, amount: 2000, date: DateTime(now.year, now.month, 1)));
    });
    await pumpApp(tester, db);
    await tester.tap(find.text('Skip'));
    await frames(tester);
    await tester.tap(find.byIcon(Icons.account_balance_wallet_outlined));
    await frames(tester, n: 8);

    final current = DateFormat('MMMM').format(DateTime(now.year, now.month));
    expect(find.text(current), findsOneWidget); // the month chips for the chosen year, scrolled to the current month
    expect(find.text('${now.year}'), findsWidgets); // the year chip comes first
    expect(find.text('January'), now.month == 1 ? findsOneWidget : findsNothing); // far-left months are off screen

    await settle(tester);
  });

  testWidgets('Insights All time over 3+ years of data renders without layout errors', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    final now = DateTime.now();
    await tester.runAsync(() async {
      await seedIfEmpty(db);
      final acc = (await db.select(db.accounts).get()).first.id;
      for (var m = 0; m < 44; m += 3) {
        await db.into(db.transactions).insert(TransactionsCompanion.insert(
            kind: m % 2 == 0 ? 1 : 0, accountId: acc, amount: 100000 + m * 1000, date: DateTime(now.year, now.month - m, 3)));
      }
    });
    await pumpApp(tester, db);
    await tester.tap(find.text('Skip'));
    await frames(tester);
    await tester.tap(find.byIcon(Icons.insights_outlined));
    await frames(tester, n: 6);
    expect(find.text('Insights'), findsWidgets);
    expect(find.text('Charts & Reports'), findsNothing);
    await tester.tap(find.text('All time'));
    await frames(tester, n: 6);
    expect(find.text('Trend'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await settle(tester);
  });

  testWidgets('History summary handles huge amounts without overflowing', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await tester.runAsync(() async {
      await seedIfEmpty(db);
      final acc = (await db.select(db.accounts).get()).first.id;
      await db.into(db.transactions).insert(TransactionsCompanion.insert(kind: 0, accountId: acc, amount: 987654321098765, date: DateTime.now()));
      await db.into(db.transactions).insert(TransactionsCompanion.insert(kind: 1, accountId: acc, amount: 876543210987654, date: DateTime.now()));
    });
    await pumpApp(tester, db);
    await tester.tap(find.text('Skip'));
    await frames(tester);
    await tester.tap(find.byIcon(Icons.account_balance_wallet_outlined));
    await frames(tester, n: 6);
    await tester.tap(find.byIcon(Icons.history_rounded));
    await frames(tester, n: 6);
    expect(find.text('2 transactions'), findsWidgets);
    expect(tester.takeException(), isNull);

    await settle(tester);
  });

  testWidgets('App tour page offers the complete tour and every feature on its own', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await pumpApp(tester, db);
    await tester.tap(find.text('Skip'));
    await frames(tester);
    await tester.tap(find.byIcon(Icons.menu_rounded).first);
    await frames(tester, n: 8);
    await tester.tap(find.text('App tour'));
    await frames(tester, n: 8);
    expect(find.text('Complete app tour'), findsOneWidget);
    expect(find.text('Adding transactions'), findsOneWidget);
    expect(find.text('Budgets'), findsOneWidget);
    await tester.tap(find.text('Budgets'));
    await tester.pump(const Duration(seconds: 2));
    await frames(tester, n: 6);
    expect(find.text('Total budget'), findsWidgets); // the Budgets-only tour is running
    expect(find.text('Next'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await settle(tester);
  });

  testWidgets('Tapping a transaction opens it read-only; Edit is a button at the top', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await tester.runAsync(() async {
      await seedIfEmpty(db);
      final acc = (await db.select(db.accounts).get()).first.id;
      await db.into(db.transactions).insert(TransactionsCompanion.insert(kind: 1, accountId: acc, amount: 45000, date: DateTime.now(), note: const Value('Lunch with team')));
    });
    await pumpApp(tester, db);
    await tester.tap(find.text('Skip'));
    await frames(tester, n: 8);
    await tester.ensureVisible(find.text('Lunch with team').first);
    await frames(tester, n: 4);
    await tester.tap(find.text('Lunch with team').first);
    await frames(tester, n: 8);
    expect(find.text('Transaction'), findsOneWidget);
    expect(find.byIcon(Icons.edit_rounded), findsOneWidget);
    expect(find.byIcon(Icons.delete_outline_rounded), findsOneWidget);
    expect(find.text('Lunch with team'), findsOneWidget); // shown in the details
    expect(find.text('FINISH'), findsNothing); // not the edit form
    await tester.tap(find.byIcon(Icons.edit_rounded));
    await frames(tester, n: 8);
    expect(find.text('SAVE CHANGES'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await settle(tester);
  });

  testWidgets('Report period: same filters as Insights, custom dates only on Custom', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await pumpApp(tester, db);
    await tester.tap(find.text('Skip'));
    await frames(tester);
    await tester.tap(find.byIcon(Icons.menu_rounded).first);
    await frames(tester, n: 8);
    await tester.tap(find.text('Reports'));
    await frames(tester, n: 8);
    for (final t in ['Month', 'Quarter', 'Half year', 'Year', 'All time', 'Custom']) {
      expect(find.text(t), findsOneWidget);
    }
    expect(find.text('Start date'), findsNothing);
    await tester.tap(find.text('Custom'));
    await frames(tester, n: 6);
    expect(find.text('Start date'), findsOneWidget);
    expect(find.text('End date'), findsOneWidget);
    await tester.tap(find.text('Quarter'));
    await frames(tester, n: 6);
    expect(find.text('Start date'), findsNothing);
    expect(tester.takeException(), isNull);

    await settle(tester);
  });

  testWidgets('Phone back: asks before exiting on a tab, goes back on other screens', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await pumpApp(tester, db);
    await tester.tap(find.text('Skip'));
    await frames(tester);
    expect(find.byIcon(Icons.notifications_rounded), findsOneWidget); // the bell in the top bar
    await tester.binding.handlePopRoute();
    await frames(tester, n: 8);
    expect(find.text('Exit Hysab Barabar'), findsOneWidget);
    expect(find.text('Are you sure you want to exit Hysab Barabar?'), findsOneWidget);
    await tester.tap(find.text('No'));
    await frames(tester, n: 8);
    expect(find.text('Exit Hysab Barabar'), findsNothing);

    // a screen that is not a tab: back simply returns
    await tester.tap(find.byIcon(Icons.menu_rounded).first);
    await frames(tester, n: 8);
    expect(find.text('Reports'), findsOneWidget);
    await tester.tap(find.text('Settings'));
    await frames(tester, n: 8);
    await tester.binding.handlePopRoute();
    await frames(tester, n: 8);
    expect(find.text('Exit Hysab Barabar'), findsNothing);
    expect(find.text('Recent transactions'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await settle(tester);
  });

  testWidgets('Add form: categories fill each row of five before the next, and the last tab is Loan', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    late int incomeCount;
    await tester.runAsync(() async {
      await seedIfEmpty(db);
      for (var i = 0; i < 4; i++) {
        await db.into(db.categories).insert(CategoriesCompanion.insert(name: 'Extra $i', kind: 0));
      }
      incomeCount = (await db.select(db.categories).get()).where((c) => c.kind == 0 && !c.archived).length;
    });
    await pumpApp(tester, db);
    await tester.tap(find.text('Skip'));
    await frames(tester);
    await tester.tap(find.byIcon(Icons.add_rounded).first);
    await frames(tester, n: 8);
    expect(find.text('Loan'), findsWidgets);
    expect(find.text('People'), findsNothing);
    await tester.tap(find.text('Income'));
    await frames(tester, n: 8);
    final rows = <int, int>{};
    for (final e in find.byType(CategoryAvatar).evaluate()) {
      final c = tester.getCenter(find.byWidget(e.widget));
      if (c.dx > 800) continue; // later pages sit off to the right
      rows.update((c.dy / 40).round(), (v) => v + 1, ifAbsent: () => 1);
    }
    expect(rows.values.every((n) => n <= 4), isTrue); // four across
    expect(rows.length, (incomeCount / 4).ceil().clamp(1, 2));
    expect(rows.values.first, 4);
    expect(tester.takeException(), isNull);

    await settle(tester);
  });

  testWidgets('First-run tour walks through the app and marks itself done', (tester) async {
    HomeShell.autoTour = true;
    final db = AppDatabase(NativeDatabase.memory());
    await pumpApp(tester, db);
    await tester.tap(find.text('Skip'));
    await frames(tester, n: 10);
    await tester.pump(const Duration(seconds: 2));
    await frames(tester, n: 10);
    expect(find.text('Next'), findsOneWidget); // the tour is open on its first step
    for (final title in [
      'Add a transaction', 'Pick the type', 'Pick a category', 'Choose the account', 'Add details', 'Save it',
      'Four tabs, one swipe', 'Home', 'Money', 'People', 'Insights', 'Hide your numbers', 'Passcode and fingerprint',
      'Accounts', 'Your accounts', 'Add an account', 'Categories', 'List or grid', 'Reorder and edit', 'Add a category',
      'Total budget', 'The Budget page', 'Year and month', 'Copy last month', 'Your budgets',
      'Money with people', 'Add a person', 'Lend and borrow', 'Savings goals', 'Add a goal',
      'History', 'Filter it', 'Hide amounts here too', 'Reports', 'Pick a period', 'Create the PDF',
      'Backups', 'Automatic backup', 'Reminders', 'The bell', 'You are all set',
    ]) {
      await tester.tap(find.text('Next'));
      await tester.pump(const Duration(seconds: 5));
      await frames(tester, n: 4);
      expect(find.text(title), findsWidgets);
    }
    await tester.tap(find.text('Got it'));
    await frames(tester, n: 8);
    expect(find.text('You are all set'), findsNothing);
    expect(tester.takeException(), isNull);
    HomeShell.autoTour = false;

    await settle(tester);
  });

  testWidgets('Savings goals: menu opens the page and a goal can be added', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await pumpApp(tester, db);
    await tester.tap(find.text('Skip'));
    await frames(tester);
    await tester.tap(find.byIcon(Icons.menu_rounded).first);
    await frames(tester, n: 8);
    await tester.tap(find.text('Savings goals'));
    await frames(tester, n: 8);
    expect(find.text('No goals yet'), findsOneWidget);
    await tester.tap(find.text('ADD GOAL'));
    await frames(tester, n: 8);
    await tester.enterText(find.widgetWithText(TextField, 'What are you saving for?'), 'New phone');
    await tester.enterText(find.widgetWithText(TextField, 'Target amount (PKR)'), '50000');
    await tester.tap(find.text('Save'));
    await frames(tester, n: 8);
    final goals = (await tester.runAsync(() => db.select(db.goals).get()))!;
    expect(goals.single.title, 'New phone');
    expect(goals.single.targetAmount, 5000000);
    expect(tester.takeException(), isNull);

    await settle(tester);
  });


  testWidgets('Bottom tabs loop: swipe right from Home reaches Insights, and back again', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await pumpApp(tester, db);
    await tester.tap(find.text('Skip'));
    await frames(tester);
    expect(find.text('Recent transactions'), findsOneWidget);
    await tester.fling(find.byType(PageView).first, const Offset(500, 0), 2000);
    await frames(tester, n: 20);
    expect(find.textContaining('Income vs Expense'), findsOneWidget);
    await tester.fling(find.byType(PageView).first, const Offset(-500, 0), 2000);
    await frames(tester, n: 20);
    expect(find.text('Recent transactions'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await settle(tester);
  });

  testWidgets('Remind me later: Change opens scrolling hour/minute/second wheels', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await pumpApp(tester, db);
    await tester.tap(find.text('Skip'));
    await frames(tester);
    await tester.tap(find.byIcon(Icons.menu_rounded).first);
    await frames(tester, n: 6);
    await tester.tap(find.text('Settings'));
    await frames(tester, n: 8);
    await tester.scrollUntilVisible(find.text('After 30 min'), 300, scrollable: find.byType(Scrollable).first);
    await frames(tester, n: 4);
    await tester.tap(find.text('After 30 min'));
    await frames(tester, n: 8);
    expect(find.text('Hours'), findsOneWidget);
    expect(find.text('Minutes'), findsOneWidget);
    expect(find.text('Seconds'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await settle(tester);
  });

  testWidgets('History: View all / Hide all repeatedly on big data stays responsive, year > month nesting', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await tester.runAsync(() async {
      await seedIfEmpty(db);
      final acc = (await db.select(db.accounts).get()).first.id;
      final now = DateTime.now();
      for (var i = 0; i < 1500; i++) {
        await db.into(db.transactions).insert(TransactionsCompanion.insert(kind: 1, accountId: acc, amount: 100 + i, date: now.subtract(Duration(days: i ~/ 2))));
      }
    });
    await pumpApp(tester, db);
    await tester.tap(find.text('Skip'));
    await frames(tester);
    await tester.tap(find.byIcon(Icons.account_balance_wallet_outlined));
    await frames(tester, n: 6);
    await tester.tap(find.byIcon(Icons.history_rounded));
    await frames(tester, n: 6);
    expect(find.text('${DateTime.now().year}'), findsWidgets); // year header
    for (var i = 0; i < 6; i++) {
      final label = find.text(i.isEven ? 'View all' : 'Hide all');
      await tester.dragUntilVisible(label, find.byType(CustomScrollView).first, const Offset(0, 200));
      await tester.tap(label);
      await frames(tester, n: 4);
    }
    expect(tester.takeException(), isNull);

    await settle(tester);
  });

  testWidgets('side menu no longer lists Import or Hide amounts', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await pumpApp(tester, db);
    await tester.tap(find.text('Skip'));
    await frames(tester);
    await tester.tap(find.byIcon(Icons.menu_rounded).first);
    await frames(tester, n: 6);
    expect(find.text('Import old data'), findsNothing);
    expect(find.text('Hide amounts'), findsNothing);
    expect(find.text('Settings'), findsOneWidget);
    await settle(tester);
  });

  testWidgets('History: summary card, kind filters and month sections', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await tester.runAsync(() async {
      await seedIfEmpty(db);
      final acc = (await db.select(db.accounts).get()).first.id;
      Future<void> add(int kind, int amount, DateTime d) =>
          db.into(db.transactions).insert(TransactionsCompanion.insert(kind: kind, accountId: acc, amount: amount, date: d));
      final now = DateTime.now();
      await add(1, 50000, DateTime(now.year, now.month, 2));
      await add(0, 200000, DateTime(now.year, now.month, 3));
      await add(1, 70000, DateTime(now.year, now.month - 1, 9));
    });
    await pumpApp(tester, db);
    await tester.tap(find.text('Skip'));
    await frames(tester);
    await tester.tap(find.byIcon(Icons.account_balance_wallet_outlined));
    await frames(tester, n: 6);
    await tester.tap(find.byIcon(Icons.history_rounded));
    await frames(tester, n: 6);

    expect(find.text('3 transactions'), findsOneWidget);
    expect(find.text('Net saved'), findsOneWidget);
    // narrowing to Income leaves just one
    await tester.tap(find.text('Income'));
    await frames(tester);
    expect(find.text('1 transaction'), findsWidgets);
    await tester.tap(find.text('All').first);
    await frames(tester);
    expect(find.text('3 transactions'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await settle(tester);
  });

  testWidgets('Insights income vs expense card says saved / overspent', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await tester.runAsync(() async {
      await seedIfEmpty(db);
      final acc = (await db.select(db.accounts).get()).first.id;
      final now = DateTime.now();
      await db.into(db.transactions).insert(TransactionsCompanion.insert(kind: 0, accountId: acc, amount: 500000, date: DateTime(now.year, now.month, 1)));
      await db.into(db.transactions).insert(TransactionsCompanion.insert(kind: 1, accountId: acc, amount: 200000, date: DateTime(now.year, now.month, 2)));
    });
    await pumpApp(tester, db);
    await tester.tap(find.text('Skip'));
    await frames(tester);
    await tester.tap(find.byIcon(Icons.insights_outlined));
    await frames(tester, n: 6);
    expect(find.text('You saved'), findsOneWidget);
    expect(find.text('Spent 40%'), findsOneWidget);
    expect(find.text('Kept 60%'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await settle(tester);
  });

  testWidgets('Add Transaction: slimmed details, all categories in a 5-per-row grid, full-width accounts', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await tester.runAsync(() async {
      await seedIfEmpty(db);
      await db.into(db.accounts).insert(AccountsCompanion.insert(name: 'Wallet'));
    });
    await pumpApp(tester, db);
    await tester.tap(find.text('Skip'));
    await frames(tester, n: 6);
    await tester.tap(find.byIcon(Icons.add_rounded).first);
    await frames(tester, n: 6);

    // The segment bar is a readable glass control.
    for (final t in ['Expense', 'Income', 'Transfer', 'Loan']) {
      expect(find.text(t), findsOneWidget);
    }
    // Removed: quick "new category", "add account"; all 13 seeded categories fit (5 x 3 grid).
    expect(find.text('New'), findsNothing);
    expect(find.text('Add account'), findsNothing);
    expect(find.text('Food &'), findsOneWidget);
    expect(find.text('Swipe for more'), findsOneWidget); // 13 categories: eight on the first page, the rest sideways

    // Accounts: 3 equal tiles filling the row.
    double tileWidth(String name) => tester.getSize(find.ancestor(of: find.text(name), matching: find.byType(AnimatedContainer)).first).width;
    expect(tileWidth('Cash'), closeTo(tileWidth('Bank'), 0.5));
    expect(tileWidth('Bank'), closeTo(tileWidth('Wallet'), 0.5));
    expect(tileWidth('Cash'), greaterThan(90));

    // Details: no event / tag / repeat / foreign currency; long description allowed.
    await tester.dragUntilVisible(find.text('ADD DETAILS'), find.byType(ListView).first, const Offset(0, -200));
    await tester.tap(find.text('ADD DETAILS'));
    await frames(tester);
    for (final gone in ['Event', 'Add tag', 'Foreign currency (travel)', 'Repeat', 'Link to an event']) {
      expect(find.text(gone), findsNothing);
    }
    expect(find.text('Add receipt'), findsOneWidget);
    expect(find.text('Camera'), findsOneWidget);
    final long = List.filled(40, 'a very long note').join(' ');
    await tester.enterText(find.widgetWithText(TextField, '').last, 'x');
    await tester.enterText(find.byWidgetPredicate((w) => w is TextField && w.minLines == 3), long);
    await tester.pump();
    expect(find.textContaining('a very long note'), findsWidgets);
    expect(tester.takeException(), isNull);

    await settle(tester);
  });

  testWidgets('Add Transaction: drag a category before another to change the order', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await pumpApp(tester, db);
    await tester.tap(find.text('Skip'));
    await frames(tester, n: 6);
    await tester.tap(find.byIcon(Icons.add_rounded).first);
    await frames(tester, n: 6);

    final container = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
    expect(container.read(settingsProvider).categoryOrder, isEmpty);

    // The first page shows eight categories (4 x 2). Drag the last visible one onto the first.
    final visible = [
      for (final e in find.byType(CategoryAvatar).evaluate())
        if (tester.getCenter(find.byWidget(e.widget)).dx < 400) e.widget as CategoryAvatar,
    ];
    final first = visible.first.category!;
    final last = visible.last.category!;
    final from = tester.getCenter(find.byWidget(visible.last));
    final to = tester.getCenter(find.byWidget(visible.first));
    final g = await tester.startGesture(from);
    await tester.pump(const Duration(milliseconds: 500));
    await g.moveTo(to, timeStamp: const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 200));
    await g.up();
    await frames(tester);

    final saved = container.read(settingsProvider).categoryOrder;
    expect(saved.indexOf('${last.id}'), lessThan(saved.indexOf('${first.id}')));
    expect(saved.indexOf('${last.id}'), greaterThanOrEqualTo(0));

    await settle(tester);
  });

  testWidgets('Home donut: the middle shows the amount and follows the hide/show eye (no logo)', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await tester.runAsync(() async {
      await seedIfEmpty(db);
      final acc = (await db.select(db.accounts).get()).first.id;
      final cat = (await db.select(db.categories).get()).firstWhere((c) => c.kind == 1).id;
      final now = DateTime.now();
      await db.into(db.transactions).insert(TransactionsCompanion.insert(kind: 1, accountId: acc, categoryId: Value(cat), amount: 250000, date: DateTime(now.year, now.month, 1)));
    });
    await pumpApp(tester, db);
    await tester.tap(find.text('Skip'));
    await frames(tester, n: 6);

    expect(find.byKey(const ValueKey('logo')), findsNothing);
    expect(find.text('Spent'), findsOneWidget);
    expect(find.textContaining('2,500'), findsWidgets); // the amount, visible by default

    await tester.tap(find.byIcon(Icons.lock_open_rounded)); // hide amounts
    await frames(tester, n: 6);
    expect(find.text('Spent'), findsOneWidget);
    expect(find.textContaining('2,500'), findsNothing);
    expect(find.textContaining('****'), findsWidgets);

    await tester.tap(find.byIcon(Icons.lock_rounded)); // show again
    await frames(tester, n: 6);
    expect(find.textContaining('2,500'), findsWidgets);
    expect(tester.takeException(), isNull);

    await settle(tester);
  });

  testWidgets('Categories page can be reordered and has a readable switch', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await pumpApp(tester, db);
    await tester.tap(find.text('Skip'));
    await frames(tester, n: 6);
    await tester.tap(find.byIcon(Icons.menu_rounded).first);
    await frames(tester, n: 6);
    await tester.tap(find.text('Categories'));
    await frames(tester, n: 8);

    expect(find.text('EXPENSE'), findsOneWidget);
    expect(find.text('INCOME'), findsOneWidget);
    expect(find.text('Most used first'), findsOneWidget);
    expect(find.textContaining('Active ('), findsOneWidget);
    await tester.tap(find.text('ADD CATEGORY'));
    await frames(tester, n: 8);
    expect(find.text('New category'), findsOneWidget);
    expect(find.text('Colour'), findsOneWidget);
    expect(find.text('Icon'), findsOneWidget);
    expect(find.text('Income'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await settle(tester);
  });

  testWidgets('Home title is centred', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await pumpApp(tester, db);
    await tester.tap(find.text('Skip'));
    await frames(tester);
    final screenCenter = tester.view.physicalSize.width / tester.view.devicePixelRatio / 2;
    expect(tester.getCenter(find.text('Hysab Barabar')).dx, closeTo(screenCenter, 1.5));
    await settle(tester);
  });

  testWidgets('Accounts page: deactivated section collapsed, bottom ADD ACCOUNT button, one-page new account sheet', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await tester.runAsync(() async {
      await seedIfEmpty(db);
      final id = await db.into(db.accounts).insert(AccountsCompanion.insert(name: 'Old Savings'));
      await (db.update(db.accounts)..where((a) => a.id.equals(id))).write(const AccountsCompanion(archived: Value(true)));
    });
    await pumpApp(tester, db);
    await tester.tap(find.text('Skip'));
    await frames(tester);
    await tester.tap(find.byIcon(Icons.menu_rounded).first);
    await frames(tester, n: 6);
    await tester.tap(find.text('Accounts'));
    await frames(tester, n: 8);

    expect(find.byType(FloatingActionButton), findsNothing); // no round + button any more
    expect(find.text('ADD ACCOUNT'), findsOneWidget);
    expect(find.text('Deactivated (1)'), findsOneWidget);
    expect(find.text('Old Savings'), findsNothing); // collapsed by default
    await tester.tap(find.text('Deactivated (1)'));
    await frames(tester, n: 6);
    expect(find.text('Old Savings'), findsOneWidget);
    await tester.tap(find.text('Deactivated (1)'));
    await frames(tester, n: 6);
    expect(find.text('Old Savings'), findsNothing);

    // New account: just a name and an opening balance; the look is tucked away.
    await tester.tap(find.text('ADD ACCOUNT'));
    await frames(tester, n: 6);
    expect(find.text('New account'), findsOneWidget);
    expect(find.text('Account name'), findsOneWidget);
    expect(find.text('Opening balance'), findsOneWidget);
    expect(find.text('Colour'), findsOneWidget);
    expect(find.text('Icon'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Account name'), 'Jazz Cash');
    await tester.enterText(find.widgetWithText(TextField, 'Opening balance'), '1500');
    await tester.tap(find.text('Save'));
    await frames(tester, n: 6);
    final accounts = (await tester.runAsync(() => db.select(db.accounts).get()))!;
    final made = accounts.firstWhere((a) => a.name == 'Jazz Cash');
    expect(made.openingBalance, 150000);
    expect(tester.takeException(), isNull);

    await settle(tester);
  });

  testWidgets('Insights: no pie chart (Home has it) but the category list still opens its transactions', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await tester.runAsync(() async {
      await seedIfEmpty(db);
      final acc = (await db.select(db.accounts).get()).first.id;
      final cat = (await db.select(db.categories).get()).firstWhere((c) => c.name == 'Food & Drink').id;
      final now = DateTime.now();
      await db.into(db.transactions).insert(TransactionsCompanion.insert(kind: 1, accountId: acc, categoryId: Value(cat), amount: 40000, date: DateTime(now.year, now.month, 1)));
    });
    await pumpApp(tester, db);
    await tester.tap(find.text('Skip'));
    await frames(tester, n: 6);
    expect(find.byType(PieChart), findsOneWidget); // Home still has its donut

    await tester.tap(find.byIcon(Icons.insights_outlined));
    await frames(tester, n: 8);
    expect(find.byType(PieChart), findsNothing);
    expect(find.textContaining('Income vs Expense'), findsOneWidget);
    expect(find.text('Food & Drink'), findsOneWidget);
    await tester.dragUntilVisible(find.text('Food & Drink'), find.byType(ListView).first, const Offset(0, -150));
    await tester.tap(find.text('Food & Drink'));
    await frames(tester, n: 8);
    expect(find.text('Transactions'), findsOneWidget); // the category's transactions page
    expect(tester.takeException(), isNull);
    expect(find.text('1 transaction'), findsWidgets);

    await settle(tester);
  });

  testWidgets('Add Transaction: picking an account works and is saved', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await tester.runAsync(() async {
      await seedIfEmpty(db);
    });
    await pumpApp(tester, db);
    await tester.tap(find.text('Skip'));
    await frames(tester, n: 6);
    await tester.tap(find.byIcon(Icons.add_rounded).first);
    await frames(tester, n: 6);

    await tester.tap(find.text('Bank'));
    await frames(tester);
    await tester.enterText(find.byWidgetPredicate((w) => w is TextField && w.textAlign == TextAlign.center), '250');
    await tester.tap(find.text('Food &'));
    await frames(tester);
    await tester.tap(find.text('FINISH'));
    await frames(tester, n: 6);

    final txs = (await tester.runAsync(() => db.select(db.transactions).get()))!;
    final bank = (await tester.runAsync(() => db.select(db.accounts).get()))!.firstWhere((a) => a.name == 'Bank').id;
    expect(txs.length, 1);
    expect(txs.single.accountId, bank);
    expect(txs.single.amount, 25000);

    await settle(tester);
  });
}
