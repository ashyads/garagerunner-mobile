import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_typography.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_header.dart';
import '../../features/clients/clients_widgets.dart';

/// Business Overview (the dashboard's `Reports.tsx`): revenue trend, service
/// breakdown, jobs per day and mechanic performance. The numbers are the
/// web page's own sample figures until reports come from the API.
class BusinessOverviewScreen extends StatelessWidget {
  const BusinessOverviewScreen({super.key});

  static const monthlyRevenue = [
    ('Sep', 320000),
    ('Oct', 410000),
    ('Nov', 380000),
    ('Dec', 520000),
    ('Jan', 480000),
    ('Feb', 560000),
  ];
  static const serviceBreakdown = [
    ('Full Service', 35),
    ('AC Repair', 20),
    ('Engine Work', 15),
    ('Brakes', 12),
    ('Electrical', 10),
    ('Other', 8),
  ];
  static const dailyJobs = [
    ('Mon', 8),
    ('Tue', 12),
    ('Wed', 6),
    ('Thu', 14),
    ('Fri', 18),
    ('Sat', 15),
    ('Sun', 4),
  ];
  static const mechanicPerf = [
    ('Ravi S.', 42, 4.8),
    ('Suresh M.', 38, 4.6),
    ('Manoj K.', 51, 4.9),
    ('Vijay P.', 29, 4.3),
  ];

  /// Brand blue first, then hues that stay readable side by side.
  static const pieColors = [
    Color(0xFF3244F9),
    Color(0xFF0EA5E9),
    Color(0xFF24A68A),
    Color(0xFFED8A0A),
    Color(0xFFDE3F66),
    Color(0xFFADB1BA),
  ];

  static const _blue = Color(0xFF3244F9);

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 14);
    final best = mechanicPerf.map((m) => m.$2).reduce(math.max);
    return Scaffold(
      backgroundColor: Tone.canvas,
      body: Column(
        children: [
          PageHeader(
            showBack: true,
            title: 'Business Overview',
            subtitle: 'Analytics and performance insights',
            actions: [
              HeaderIconButton(
                icon: LucideIcons.calendar,
                tooltip: 'Last 6 months',
                onTap: () => toast(context, 'Showing the last 6 months'),
              ),
              const SizedBox(width: 8),
              HeaderIconButton(
                icon: LucideIcons.download,
                tooltip: 'Export PDF',
                onTap: () => toast(context, 'Export PDF is coming soon'),
              ),
            ],
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                16,
                14,
                16,
                32 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                SectionCard(
                  title: 'Revenue Trend',
                  action: Text(
                    'Last 6 months',
                    style: AppText.xs.copyWith(color: Tone.muted),
                  ),
                  child: SizedBox(
                    height: 220,
                    child: CustomPaint(
                      painter: _AreaPainter(
                        [for (final m in monthlyRevenue) m.$2.toDouble()],
                        [for (final m in monthlyRevenue) m.$1],
                      ),
                    ),
                  ),
                ),
                gap,
                SectionCard(
                  title: 'Service Breakdown',
                  child: Row(
                    children: [
                      SizedBox(
                        width: 140,
                        height: 140,
                        child: CustomPaint(
                          painter: _DonutPainter([
                            for (final s in serviceBreakdown) s.$2.toDouble(),
                          ], pieColors),
                        ),
                      ),
                      const SizedBox(width: 18),
                      Expanded(
                        child: Column(
                          children: [
                            for (final (i, s) in serviceBreakdown.indexed)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 10,
                                      height: 10,
                                      decoration: BoxDecoration(
                                        color: pieColors[i],
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        s.$1,
                                        style: AppText.xs.copyWith(
                                          color: Tone.muted,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      '${s.$2}%',
                                      style: AppText.xs.copyWith(
                                        color: Tone.ink,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                gap,
                SectionCard(
                  title: 'Jobs per Day (This Week)',
                  child: SizedBox(
                    height: 180,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (final d in dailyJobs)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  Text(
                                    '${d.$2}',
                                    style: AppText.xs.copyWith(
                                      color: Tone.body,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Container(
                                    height: 120 * d.$2 / 18,
                                    decoration: const BoxDecoration(
                                      color: _blue,
                                      borderRadius: BorderRadius.vertical(
                                        top: Radius.circular(4),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    d.$1,
                                    style: AppText.xs.copyWith(
                                      color: Tone.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                gap,
                SectionCard(
                  title: 'Mechanic Performance (This Month)',
                  child: Column(
                    children: [
                      for (final (i, m) in mechanicPerf.indexed) ...[
                        if (i > 0) const SizedBox(height: 16),
                        Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              alignment: Alignment.center,
                              decoration: const BoxDecoration(
                                color: Tone.wash,
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                m.$1
                                    .split(' ')
                                    .map((w) => w.isEmpty ? '' : w[0])
                                    .join(),
                                style: AppText.xs.copyWith(
                                  color: Tone.body,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          m.$1,
                                          style: AppText.sm.copyWith(
                                            color: Tone.ink,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        '${m.$2} jobs',
                                        style: AppText.xs.copyWith(
                                          color: Tone.muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(99),
                                    child: LinearProgressIndicator(
                                      value: m.$2 / best,
                                      minHeight: 6,
                                      backgroundColor: Tone.wash,
                                      color: _blue,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              '★ ${m.$3}',
                              style: AppText.xs.copyWith(
                                color: Tone.ink,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Smooth revenue line with a soft fill, ₹K gridlines and month labels.
class _AreaPainter extends CustomPainter {
  _AreaPainter(this.values, this.labels);

  final List<double> values;
  final List<String> labels;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 44.0, bottom = 22.0, top = 8.0;
    final w = size.width - left, h = size.height - bottom - top;
    const steps = [0, 150000, 300000, 450000, 600000];
    const maxV = 600000.0;
    final grid = Paint()
      ..color = Tone.hairline
      ..strokeWidth = 1;
    for (final v in steps) {
      final y = top + h - h * v / maxV;
      canvas.drawLine(Offset(left, y), Offset(size.width, y), grid);
      _text(canvas, '₹${v ~/ 1000}K', Offset(0, y - 7), 40, TextAlign.left);
    }
    Offset at(int i) => Offset(
      left + w * (i + 0.5) / values.length,
      top + h - h * values[i] / maxV,
    );
    final line = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < values.length; i++) {
      final a = at(i - 1), b = at(i);
      final mx = (a.dx + b.dx) / 2;
      line.cubicTo(mx, a.dy, mx, b.dy, b.dx, b.dy);
    }
    final fill = Path.from(line)
      ..lineTo(at(values.length - 1).dx, top + h)
      ..lineTo(at(0).dx, top + h)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x2E3244F9), Color(0x003244F9)],
        ).createShader(Rect.fromLTWH(0, top, size.width, h)),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = const Color(0xFF3244F9)
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke,
    );
    for (var i = 0; i < labels.length; i++) {
      _text(
        canvas,
        labels[i],
        Offset(at(i).dx - 20, size.height - 16),
        40,
        TextAlign.center,
      );
    }
  }

  void _text(Canvas c, String s, Offset o, double width, TextAlign align) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: const TextStyle(fontSize: 11, color: Tone.muted),
      ),
      textAlign: align,
      textDirection: TextDirection.ltr,
    )..layout(minWidth: width, maxWidth: width);
    tp.paint(c, o);
  }

  @override
  bool shouldRepaint(_AreaPainter old) => old.values != values;
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.values, this.colors);

  final List<double> values;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final total = values.fold<double>(0, (a, b) => a + b);
    final r = math.min(size.width, size.height) / 2;
    const thickness = 0.375; // inner 50 of outer 80, as on the web
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: r * (1 - thickness / 2),
    );
    var start = -math.pi / 2;
    for (final (i, v) in values.indexed) {
      final sweep = v / total * math.pi * 2;
      canvas.drawArc(
        rect,
        start,
        sweep,
        false,
        Paint()
          ..color = colors[i % colors.length]
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * thickness,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) => old.values != values;
}
