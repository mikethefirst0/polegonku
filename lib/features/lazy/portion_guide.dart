import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// «Тарелка и ладонь»: порции без весов и подсчёта калорий.
class PlatePart {
  final String title;
  final String share;
  final String examples;
  const PlatePart(this.title, this.share, this.examples);
}

const plateParts = <PlatePart>[
  PlatePart(
    'Овощи',
    'половина',
    'Огурцы, помидоры, капуста, морковь, кабачки, зелень, грибы. '
        'Свежие, тушёные, квашеные, замороженные — любые.',
  ),
  PlatePart(
    'Белок',
    'четверть',
    'Курица, рыба, яйца, творог, нежирное мясо, тофу. '
        'Порция примерно с ладонь без пальцев.',
  ),
  PlatePart(
    'Гарнир',
    'четверть',
    'Гречка, рис, макароны, картофель, бобовые, хлеб, фрукты. '
        'Порция примерно с кулак.',
  ),
];

class HandMeasure {
  final IconData icon;
  final String hand;
  final String what;
  const HandMeasure(this.icon, this.hand, this.what);
}

const handMeasures = <HandMeasure>[
  HandMeasure(Icons.back_hand_outlined, 'Ладонь', 'мясо, рыба, птица'),
  HandMeasure(Icons.sports_mma_outlined, 'Кулак', 'крупа, макароны, картофель'),
  HandMeasure(Icons.sign_language_outlined, 'Две горсти', 'овощи и зелень'),
  HandMeasure(
    Icons.thumb_up_alt_outlined,
    'Большой палец',
    'масло, орехи, сыр',
  ),
];

class PlateExample {
  final String title;
  final String parts;
  const PlateExample(this.title, this.parts);
}

const plateExamples = <PlateExample>[
  PlateExample(
    'Обычный ужин',
    'Гречка с кулак, куриное бедро без кожи, полтарелки салата из капусты.',
  ),
  PlateExample(
    'Когда лень готовить',
    'Пельмени на четверть тарелки, к ним яйцо или творог и замороженные овощи из микроволновки.',
  ),
  PlateExample(
    'Суп тоже считается',
    'Овощной суп или борщ закрывают овощную половину. К нему — кусок мяса и ломтик хлеба.',
  ),
  PlateExample(
    'Место для сладкого',
    'Десерт удобно положить на место гарнира, а не «сверх». Запрещать его не нужно.',
  ),
];

const _plateSource =
    'https://professional.diabetes.org/sites/dpro/files/2025-05/PE25-Plan-Your-Plate-FINAL-5-22-25.pdf';

class PortionGuidePage extends StatelessWidget {
  const PortionGuidePage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final muted = t.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    final colors = [scheme.primary, scheme.tertiary, scheme.secondary];
    return Scaffold(
      appBar: AppBar(title: const Text('Тарелка и ладонь')),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Text(
                'Способ собрать порцию без весов и подсчёта: делим тарелку '
                'диаметром около 23 см на три части.',
                style: t.bodyLarge,
              ),
              const SizedBox(height: 16),
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Semantics(
                        label:
                            'Схема тарелки: половина — овощи, четверть — белок, '
                            'четверть — гарнир',
                        child: SizedBox(
                          height: 180,
                          width: 180,
                          child: CustomPaint(
                            painter: _PlatePainter(
                              colors: colors,
                              rim: scheme.outlineVariant,
                              gap: scheme.surface,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      for (var i = 0; i < plateParts.length; i++)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Container(
                                  width: 14,
                                  height: 14,
                                  decoration: BoxDecoration(
                                    color: colors[i],
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${plateParts[i].title} — ${plateParts[i].share}',
                                      style: t.titleSmall,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(plateParts[i].examples, style: muted),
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
              const SizedBox(height: 20),
              Text('Мерка рукой', style: t.titleMedium),
              const SizedBox(height: 2),
              Text(
                'Когда тарелки нет: в гостях, в столовой, с контейнером.',
                style: muted,
              ),
              const SizedBox(height: 8),
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    children: [
                      for (final h in handMeasures)
                        ListTile(
                          leading: CircleAvatar(
                            radius: 18,
                            backgroundColor: scheme.primaryContainer,
                            foregroundColor: scheme.onPrimaryContainer,
                            child: Icon(h.icon, size: 20),
                          ),
                          title: Text(h.hand),
                          subtitle: Text(h.what),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text('Как это выглядит', style: t.titleMedium),
              const SizedBox(height: 8),
              for (final e in plateExamples)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(e.title, style: t.titleSmall),
                        const SizedBox(height: 4),
                        Text(e.parts),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              Text(
                'Схема тарелки — «Diabetes Plate» Американской диабетической '
                'ассоциации. Она создана для людей с диабетом, но ассоциация '
                'называет её полезной всем, кто хочет следить за порциями '
                'без подсчёта. Мерка рукой — бытовая '
                'прикидка, а не измерение: ладонь у всех разная, зато всегда '
                'с собой.',
                style: muted,
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () => launchUrl(
                    Uri.parse(_plateSource),
                    mode: LaunchMode.externalApplication,
                  ),
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Первоисточник (на английском)'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlatePainter extends CustomPainter {
  final List<Color> colors;
  final Color rim;
  final Color gap;
  const _PlatePainter({
    required this.colors,
    required this.rim,
    required this.gap,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    canvas.drawCircle(center, radius, Paint()..color = rim);
    final rect = Rect.fromCircle(center: center, radius: radius - 8);
    // Левая половина — овощи, правая верхняя четверть — белок, нижняя — гарнир.
    const starts = [math.pi / 2, -math.pi / 2, 0.0];
    const sweeps = [math.pi, math.pi / 2, math.pi / 2];
    for (var i = 0; i < 3; i++) {
      canvas.drawArc(
        rect,
        starts[i],
        sweeps[i],
        true,
        Paint()..color = colors[i],
      );
    }
    final line = Paint()
      ..color = gap
      ..strokeWidth = 4;
    canvas.drawLine(
      center.translate(0, -radius + 8),
      center.translate(0, radius - 8),
      line,
    );
    canvas.drawLine(center, center.translate(radius - 8, 0), line);
  }

  @override
  bool shouldRepaint(_PlatePainter old) =>
      old.colors != colors || old.rim != rim || old.gap != gap;
}
