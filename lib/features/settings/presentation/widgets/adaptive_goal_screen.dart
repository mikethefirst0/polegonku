import 'package:flutter/material.dart';
import 'package:logging/logging.dart';
import 'package:opennutritracker/core/domain/entity/adaptive_goal_entity.dart';
import 'package:opennutritracker/core/domain/entity/body_weight_unit_entity.dart';
import 'package:opennutritracker/core/domain/usecase/adaptive_goal_usecase.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/calc/unit_calc.dart';
import 'package:opennutritracker/core/utils/energy_display.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Shows the review of the calorie goal against observed expenditure and
/// lets the user accept a proposed change. All goal math lives in the usecase.
class AdaptiveGoalScreen extends StatefulWidget {
  /// Injectable for widget tests.
  final AdaptiveGoalUsecase? usecase;

  /// Refreshes everything that shows the goal, after a change was stored.
  final Future<void> Function() onApplied;

  final BodyWeightUnit bodyWeightUnit;

  const AdaptiveGoalScreen({
    super.key,
    required this.onApplied,
    this.bodyWeightUnit = BodyWeightUnit.kg,
    this.usecase,
  });

  @override
  State<AdaptiveGoalScreen> createState() => _AdaptiveGoalScreenState();
}

class _AdaptiveGoalScreenState extends State<AdaptiveGoalScreen> {
  final _log = Logger('AdaptiveGoalScreen');
  late final AdaptiveGoalUsecase _usecase =
      widget.usecase ?? locator<AdaptiveGoalUsecase>();

  AdaptiveGoalReview? _review;

  /// The accepted change, once it is stored.
  AdaptiveGoalProposal? _applied;
  bool _failed = false;
  bool _applying = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _review = null;
      _failed = false;
    });
    try {
      final review = await _usecase.review();
      if (mounted) setState(() => _review = review);
    } catch (error, stackTrace) {
      _log.severe('Adaptive goal review failed', error, stackTrace);
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _apply(AdaptiveGoalProposal proposal) async {
    if (_applying) return;
    final messenger = ScaffoldMessenger.of(context);
    final l10n = S.of(context);
    setState(() => _applying = true);
    var applied = false;
    var stale = false;
    try {
      applied = await _usecase.apply(proposal);
      if (applied) {
        await widget.onApplied();
      } else {
        stale = true;
      }
    } catch (error, stackTrace) {
      _log.severe('Applying the adaptive goal failed', error, stackTrace);
      // A failed refresh does not undo a stored change.
      if (!applied) {
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.adaptiveGoalApplyError)),
        );
      }
    }
    if (!mounted) return;
    setState(() {
      _applying = false;
      if (applied) _applied = proposal;
    });
    if (stale) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.adaptiveGoalStale)));
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.adaptiveGoalTitle)),
      body: SafeArea(child: _body(context, l10n)),
    );
  }

  Widget _body(BuildContext context, S l10n) {
    final applied = _applied;
    if (applied != null) {
      return _page([
        _Status(
          icon: Icons.check_circle_rounded,
          title: l10n.adaptiveGoalAppliedTitle,
          message: l10n.adaptiveGoalAppliedMessage(
            _energy(context, applied.proposedGoalKcal),
          ),
        ),
        _primaryButton(
          MaterialLocalizations.of(context).okButtonLabel,
          () => Navigator.of(context).pop(),
        ),
      ]);
    }
    if (_failed) {
      return _page([
        _Status(
          icon: Icons.error_outline_rounded,
          title: l10n.adaptiveGoalLoadError,
        ),
        _primaryButton(l10n.adaptiveGoalRetry, _load),
      ]);
    }
    return switch (_review) {
      null => const Center(child: CircularProgressIndicator()),
      final AdaptiveGoalNeedsData needs => _needsData(l10n, needs),
      AdaptiveGoalBlocked(:final reason) => _page([
        _Status(
          icon: Icons.pause_circle_outline_rounded,
          title: l10n.adaptiveGoalBlockedTitle,
          message: switch (reason) {
            AdaptiveGoalBlock.underAge => l10n.adaptiveGoalBlockedUnderAge,
            AdaptiveGoalBlock.noisyWeight => l10n.adaptiveGoalBlockedNoisy,
            AdaptiveGoalBlock.implausible =>
              l10n.adaptiveGoalBlockedImplausible,
            AdaptiveGoalBlock.minimumReached => l10n.adaptiveGoalBlockedMinimum,
            AdaptiveGoalBlock.underweight =>
              l10n.adaptiveGoalBlockedUnderweight,
            AdaptiveGoalBlock.adjustmentLimit => l10n.adaptiveGoalBlockedLimit,
          },
        ),
      ]),
      AdaptiveGoalCoolingDown(:final estimate, :final nextReviewDay) => _page([
        _Status(
          icon: Icons.hourglass_top_rounded,
          title: l10n.adaptiveGoalCoolingTitle,
          message: l10n.adaptiveGoalCoolingMessage(
            MaterialLocalizations.of(context).formatMediumDate(nextReviewDay),
          ),
        ),
        _estimateCard(context, l10n, estimate),
      ]),
      AdaptiveGoalOnTrack(:final estimate) => _page([
        _Status(
          icon: Icons.check_circle_outline_rounded,
          title: l10n.adaptiveGoalOnTrackTitle,
          message: l10n.adaptiveGoalOnTrackMessage,
        ),
        _estimateCard(context, l10n, estimate),
      ]),
      final AdaptiveGoalProposal proposal => _proposal(context, l10n, proposal),
    };
  }

  Widget _needsData(S l10n, AdaptiveGoalNeedsData needs) {
    return _page([
      _Status(
        icon: Icons.query_stats_rounded,
        title: l10n.adaptiveGoalNeedsDataTitle,
        message: l10n.adaptiveGoalNeedsDataMessage,
      ),
      AppCard(
        padding: const EdgeInsets.all(Dimens.spacing16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Progress(
              label: l10n.adaptiveGoalLoggedDaysLabel,
              value: needs.loggedDays,
              required: needs.requiredLoggedDays,
            ),
            _Progress(
              label: l10n.adaptiveGoalWeighInsLabel,
              value: needs.weighIns,
              required: needs.requiredWeighIns,
            ),
            _Progress(
              label: l10n.adaptiveGoalSpanLabel,
              value: needs.weighInSpanDays,
              required: needs.requiredWeighInSpanDays,
            ),
            if (needs.needsRecentWeighIn)
              Text(l10n.adaptiveGoalNeedsRecentWeighIn),
          ],
        ),
      ),
    ]);
  }

  Widget _proposal(BuildContext context, S l10n, AdaptiveGoalProposal p) {
    final theme = Theme.of(context);
    final sign = p.changeKcal < 0 ? '−' : '+';
    return _page([
      AppCard(
        padding: const EdgeInsets.all(Dimens.spacing16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.adaptiveGoalProposedLabel,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: Dimens.spacing8),
            Text(
              _energy(context, p.proposedGoalKcal),
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: Dimens.spacing8),
            _Row(
              l10n.adaptiveGoalCurrentLabel,
              _energy(context, p.currentGoalKcal),
            ),
            _Row(
              l10n.adaptiveGoalChangeLabel,
              '$sign${_energy(context, p.changeKcal.abs())}',
            ),
            if (p.currentAdjustmentKcal != 0) ...[
              const SizedBox(height: Dimens.spacing8),
              Text(
                l10n.adaptiveGoalReplacesAdjustment(
                  '${p.currentAdjustmentKcal < 0 ? '−' : '+'}'
                  '${_energy(context, p.currentAdjustmentKcal.abs())}',
                ),
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: Dimens.spacing8),
            Text(
              l10n.adaptiveGoalBeforeActivityNote,
              style: theme.textTheme.bodySmall,
            ),
            if (p.isPartial) ...[
              const SizedBox(height: Dimens.spacing8),
              Text(
                l10n.adaptiveGoalPartialNote,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
      _estimateCard(context, l10n, p.estimate),
      _primaryButton(
        l10n.adaptiveGoalApply,
        _applying ? null : () => _apply(p),
        busy: _applying,
        identifier: 'adaptive-goal-apply',
      ),
    ]);
  }

  Widget _estimateCard(BuildContext context, S l10n, ExpenditureEstimate e) {
    final metric = widget.bodyWeightUnit == BodyWeightUnit.kg;
    // Weekly changes are too small for stones, so stone users see pounds.
    final change = metric
        ? e.weeklyWeightChangeKg
        : UnitCalc.kgToLbs(e.weeklyWeightChangeKg);
    final changeUnit = metric ? l10n.kgLabel : l10n.lbsLabel;
    final sign = change < 0 ? '−' : '+';
    return AppCard(
      padding: const EdgeInsets.all(Dimens.spacing16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.adaptiveGoalEvidenceTitle,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: Dimens.spacing8),
          _Row(
            l10n.adaptiveGoalExpenditureLabel,
            _energy(context, e.observedKcal),
          ),
          _Row(
            l10n.adaptiveGoalIntakeLabel,
            _energy(context, e.averageIntakeKcal),
          ),
          _Row(
            l10n.adaptiveGoalWeightChangeLabel,
            '$sign${change.abs().toStringAsFixed(2)} $changeUnit',
          ),
          _Row(l10n.adaptiveGoalLoggedDaysLabel, '${e.loggedDays}'),
          _Row(l10n.adaptiveGoalWeighInsLabel, '${e.weighIns}'),
        ],
      ),
    );
  }

  String _energy(BuildContext context, double kcal) =>
      EnergyDisplay.formatWithUnit(context, kcal);

  Widget _page(List<Widget> children) => ListView(
    padding: const EdgeInsets.all(Dimens.spacing16),
    children: [
      for (final child in children)
        Padding(
          padding: const EdgeInsets.only(bottom: Dimens.spacing16),
          child: child,
        ),
    ],
  );

  Widget _primaryButton(
    String label,
    VoidCallback? onPressed, {
    bool busy = false,
    String? identifier,
  }) {
    final button = FilledButton(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(Dimens.minTouchTarget),
      ),
      onPressed: onPressed,
      child: busy
          ? const SizedBox.square(
              dimension: Dimens.spacing20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Text(label, textAlign: TextAlign.center),
    );
    return identifier == null
        ? button
        : Semantics(identifier: identifier, child: button);
  }
}

class _Status extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;

  const _Status({required this.icon, required this.title, this.message});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Icon(icon, size: 48, color: theme.colorScheme.primary),
        const SizedBox(height: Dimens.spacing12),
        Text(
          title,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge,
        ),
        if (message != null) ...[
          const SizedBox(height: Dimens.spacing8),
          Text(message!, textAlign: TextAlign.center),
        ],
      ],
    );
  }
}

/// A label and its value. Wraps instead of overflowing with large fonts.
class _Row extends StatelessWidget {
  final String label;
  final String value;

  const _Row(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Dimens.spacing4),
      child: MergeSemantics(
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: Dimens.spacing16,
          children: [
            Text(label),
            Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  final String label;
  final int value;
  final int required;

  const _Progress({
    required this.label,
    required this.value,
    required this.required,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Dimens.spacing8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Row(label, '${value.clamp(0, required)} / $required'),
          ExcludeSemantics(
            child: LinearProgressIndicator(
              value: (value / required).clamp(0.0, 1.0),
            ),
          ),
        ],
      ),
    );
  }
}
