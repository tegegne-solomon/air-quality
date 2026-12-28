import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/ui.dart';
import '../../../../models/air_quality_models.dart';

class AboutView extends StatelessWidget {
  const AboutView({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textColor = theme.colorScheme.onSurface;
    final secondary = textColor.withValues(alpha: 0.62);
    final width = MediaQuery.of(context).size.width;
    final border = theme.dividerTheme.color ?? const Color(0xFFE2E8F0);

    return SingleChildScrollView(
      padding: EdgeInsets.all(width < 600 ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'About & methodology',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: textColor,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            'How the monitoring system works, what the sensors measure and how readings are interpreted.',
            style: TextStyle(fontSize: 13, color: secondary),
          ),
          const SizedBox(height: 18),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Icon(Icons.air_rounded, size: 19, color: theme.colorScheme.primary),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Ethiopia Air Quality Monitor',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: textColor),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'An integrated IoT engineering project that compares ambient air quality between monitored '
                    'locations in Addis Ababa. Each station uses an ESP32 node to measure temperature, humidity, '
                    'gas and particulate matter. Readings are stored by a Cloudflare Worker API with a D1 database, '
                    'and this Flutter dashboard presents live status, history, alerts, multi-station comparisons '
                    'and AI-assisted interpretations.',
                    style: TextStyle(fontSize: 13.5, height: 1.55, color: textColor),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              const spacing = 12.0;
              final columns = constraints.maxWidth >= 820 ? 3 : 1;
              final cardWidth = (constraints.maxWidth - spacing * (columns - 1)) / columns;
              final steps = const [
                (
                  icon: Icons.sensors_rounded,
                  title: '1 · Sensor nodes',
                  text: 'ESP32 stations read DHT22, MQ135 and DSM501A sensors and post JSON readings '
                      'to the API with a per-device key.',
                ),
                (
                  icon: Icons.cloud_outlined,
                  title: '2 · Worker API + D1',
                  text: 'The server validates and stores readings, tracks device state and alerts, '
                      'aggregates history and caches geocoding and AI reports.',
                ),
                (
                  icon: Icons.dashboard_customize_outlined,
                  title: '3 · Flutter dashboard',
                  text: 'The web app polls live values, explores history and alerts, compares stations '
                      'and exports CSV or plain-text reports.',
                ),
              ];
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  for (final step in steps)
                    SizedBox(
                      width: cardWidth,
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: theme.cardTheme.color,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(step.icon, size: 20, color: theme.colorScheme.primary),
                            const SizedBox(height: 10),
                            Text(
                              step.title,
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: textColor),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              step.text,
                              style: TextStyle(fontSize: 12.5, height: 1.5, color: secondary),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 20),
          SectionHeader(
            title: 'Sensors & specifications',
            subtitle: 'Raw measurements reported by each station.',
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: const Column(
                children: [
                  _SensorRow(
                    name: 'DHT22',
                    measures: 'Temperature & humidity',
                    unit: '°C / % RH',
                    desc: 'Digital temperature and capacitive humidity sensor for ambient conditions.',
                  ),
                  Divider(height: 26),
                  _SensorRow(
                    name: 'MQ135',
                    measures: 'Air quality / gases (NH₃, NOₓ, alcohol, benzene, smoke, CO₂)',
                    unit: 'Raw ADC (0–4095)',
                    desc: 'Broad-spectrum gas sensor. Values are uncalibrated raw analog-to-digital '
                        'readings and indicate relative changes rather than gas concentration.',
                  ),
                  Divider(height: 26),
                  _SensorRow(
                    name: 'DSM501A',
                    measures: 'Dust / particulate matter',
                    unit: 'pcs / 0.01 ft³',
                    desc: 'Optical dust sensor reporting an approximate particle count per 0.01 cubic '
                        'feet; a low-range field is stored when supplied by the firmware.',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          SectionHeader(
            title: 'Thresholds & alert logic',
            subtitle: 'Applied consistently in the Worker API and this dashboard.',
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      _ThresholdTile(
                        title: 'Dust particles',
                        good: 'Good ≤ ${AirQualityThresholds.dustModerate.toStringAsFixed(0)} pcs',
                        moderate:
                            'Moderate ${AirQualityThresholds.dustModerate.toStringAsFixed(0)}–${AirQualityThresholds.dustPoor.toStringAsFixed(0)} pcs',
                        poor: 'Poor > ${AirQualityThresholds.dustPoor.toStringAsFixed(0)} pcs',
                      ),
                      _ThresholdTile(
                        title: 'MQ135 gas (raw ADC)',
                        good: 'Good ≤ ${AirQualityThresholds.gasModerate} ADC',
                        moderate: 'Moderate ${AirQualityThresholds.gasModerate}–${AirQualityThresholds.gasPoor} ADC',
                        poor: 'Poor > ${AirQualityThresholds.gasPoor} ADC',
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '• A station is marked offline when no reading arrives for 120 seconds.\n'
                    '• An alarm is raised after 3 consecutive readings with gas or dust above the poor '
                    'threshold, and clears after 3 consecutive readings below it.\n'
                    '• A sensor fault is flagged when eight consecutive samples are identical.\n'
                    '• Gas and dust thresholds are relative starting points for a prototype and should be '
                    're-tuned after field calibration.',
                    style: TextStyle(fontSize: 12.5, height: 1.6, color: secondary),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: border),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded, size: 18, color: secondary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Disclaimer: gas and dust values are relative, uncalibrated readings and are not '
                    'certified measurements. Sensors from different nodes can differ slightly, so '
                    'comparisons are indicative and qualitative. AI-generated interpretations describe '
                    'possible explanations, not confirmed causes.',
                    style: TextStyle(fontSize: 12.5, height: 1.55, color: secondary),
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

class _SensorRow extends StatelessWidget {
  final String name;
  final String measures;
  final String unit;
  final String desc;

  const _SensorRow({
    required this.name,
    required this.measures,
    required this.unit,
    required this.desc,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textColor = theme.colorScheme.onSurface;
    final secondary = textColor.withValues(alpha: 0.62);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(name, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: textColor)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: theme.dividerTheme.color ?? const Color(0xFFE2E8F0)),
              ),
              child: Text(unit, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: secondary)),
            ),
          ],
        ),
        const SizedBox(height: 5),
        Text(
          'Measures: $measures',
          style: TextStyle(fontWeight: FontWeight.w600, color: textColor, fontSize: 13),
        ),
        const SizedBox(height: 4),
        Text(desc, style: TextStyle(fontSize: 12.5, height: 1.5, color: secondary)),
      ],
    );
  }
}

class _ThresholdTile extends StatelessWidget {
  final String title;
  final String good;
  final String moderate;
  final String poor;

  const _ThresholdTile({
    required this.title,
    required this.good,
    required this.moderate,
    required this.poor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final textColor = theme.colorScheme.onSurface;
    Widget line(Color color, String text) => Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 7),
              Text(text, style: TextStyle(fontSize: 12.5, color: textColor)),
            ],
          ),
        );
    return Container(
      constraints: const BoxConstraints(minWidth: 240),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: theme.dividerTheme.color ?? const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: textColor)),
          line(isDark ? const Color(0xFF4ADE80) : const Color(0xFF15803D), good),
          line(isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309), moderate),
          line(isDark ? const Color(0xFFF87171) : const Color(0xFFB91C1C), poor),
        ],
      ),
    );
  }
}
