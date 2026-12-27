import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/adaptive_goal_entity.dart';
import 'package:opennutritracker/core/domain/usecase/adaptive_goal_usecase.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/features/settings/presentation/widgets/adaptive_goal_screen.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

const _estimate = ExpenditureEstimate(
  observedKcal: 2300,
  averageIntakeKcal: 2000,
  averageActivityKcal: 0,
  weeklyWeightChangeKg: -0.27,
  uncertaintyKcal: 100,
  loggedDays: 20,
  weighIns: 10,
);

const _proposal = AdaptiveGoalProposal(
  estimate: _estimate,
  currentAdjustmentKcal: 0,
  proposedAdjustmentKcal: -200,
  currentGoalKcal: 2100,
  proposedGoalKcal: 1900,
  isPartial: true,
);

class _FakeUsecase implements AdaptiveGoalUsecase {
  _FakeUsecase(this.result, {this.applyResult = true});

  /// The review to return; an exception is thrown instead.
  Object result;
  final bool applyResult;
  int applyCalls = 0;

  @override
  Future<AdaptiveGoalReview> review() async {
    final current = result;
    if (current is AdaptiveGoalReview) return current;
    throw current;
  }

  @override
  Future<bool> apply(AdaptiveGoalProposal proposal) async {
    applyCalls++;
    return applyResult;
  }
}

Future<void> _pump(
  WidgetTester tester,
  _FakeUsecase usecase, {
  Future<void> Function()? onApplied,
  double textScale = 1,
}) async {
  tester.view.physicalSize = const Size(360, 700);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ChangeNotifierProvider(
      create: (_) => EnergyUnitProvider(),
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: const [
          S.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: S.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: AdaptiveGoalScreen(
          usecase: usecase,
          onApplied: onApplied ?? () async {},
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tapApply(WidgetTester tester) async {
  await tester.scrollUntilVisible(find.text('Apply new goal'), 200);
  expect(find.bySemanticsIdentifier('adaptive-goal-apply'), findsOneWidget);
  await tester.tap(find.text('Apply new goal'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('applies a proposal and refreshes the app', (tester) async {
    final usecase = _FakeUsecase(_proposal);
    var refreshed = 0;
    await _pump(tester, usecase, onApplied: () async => refreshed++);
    expect(find.text('1900 kcal'), findsOneWidget);

    await _tapApply(tester);

    expect(usecase.applyCalls, 1);
    expect(refreshed, 1);
    expect(find.text('Goal updated'), findsOneWidget);
  });

  testWidgets('warns when replacing a manual adjustment', (tester) async {
    final usecase = _FakeUsecase(
      const AdaptiveGoalProposal(
        estimate: _estimate,
        currentAdjustmentKcal: -150,
        proposedAdjustmentKcal: -200,
        currentGoalKcal: 1950,
        proposedGoalKcal: 1900,
        isPartial: false,
      ),
    );
    await _pump(tester, usecase);

    expect(
      find.text('This replaces your current manual adjustment (−150 kcal).'),
      findsOneWidget,
    );
  });

  testWidgets('a stale proposal is not reported as applied', (tester) async {
    final usecase = _FakeUsecase(_proposal, applyResult: false);
    var refreshed = 0;
    await _pump(tester, usecase, onApplied: () async => refreshed++);

    await _tapApply(tester);

    expect(refreshed, 0);
    expect(find.text('Goal updated'), findsNothing);
    expect(
      find.text('Your records changed. The review was updated.'),
      findsOneWidget,
    );
  });

  testWidgets('a failed review can be retried', (tester) async {
    final usecase = _FakeUsecase(Exception('boom'));
    await _pump(tester, usecase);
    expect(find.text('Could not review your goal'), findsOneWidget);

    usecase.result = const AdaptiveGoalBlocked(AdaptiveGoalBlock.noisyWeight);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(find.text('Goal left unchanged'), findsOneWidget);
  });

  testWidgets('shows what data is missing with large text', (tester) async {
    await _pump(
      tester,
      _FakeUsecase(
        const AdaptiveGoalNeedsData(
          loggedDays: 3,
          requiredLoggedDays: 14,
          weighIns: 1,
          requiredWeighIns: 6,
          weighInSpanDays: 0,
          requiredWeighInSpanDays: 14,
          needsRecentWeighIn: true,
        ),
      ),
      textScale: 2,
    );

    expect(find.text('Not enough data yet'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('3 / 14'), 200);
    expect(tester.takeException(), isNull);
  });
}
