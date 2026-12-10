import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/app_services.dart';
import '../../core/occasions/occasions.dart';
import '../../core/theme.dart';
import '../../services/occasion_service.dart';

/// Today's greeting on Home ("Shubho Maha Ashtami", "Happy New Year 2027"),
/// in the occasion's colours. Nothing on an ordinary day.
class OccasionGreeting extends StatelessWidget {
  const OccasionGreeting({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<OccasionDay?>(
      valueListenable: AppScope.of(context).occasion,
      builder: (context, day, _) => AnimatedSize(
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 380),
          child: day == null
              ? const SizedBox(width: double.infinity)
              : Padding(key: ValueKey(day), padding: const EdgeInsets.only(top: 14), child: _GreetingCard(day)),
        ),
      ),
    );
  }
}

class _GreetingCard extends StatelessWidget {
  const _GreetingCard(this.day);

  final OccasionDay day;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = context.brand;
    return Semantics(
      container: true,
      label: '${day.title}. ${day.subtitle}',
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: brand.gradient,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(color: brand.bright.withValues(alpha: 0.3), blurRadius: 18, offset: const Offset(0, 8)),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), shape: BoxShape.circle),
                  child: Icon(iconOf(day.look), color: Colors.white, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        day.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w900),
                      ),
                      const SizedBox(height: 1),
                      Builder(
                        builder: (context) {
                          final style = theme.textTheme.bodySmall?.copyWith(
                            color: Colors.white.withValues(alpha: 0.88),
                            fontWeight: FontWeight.w600,
                          );
                          return day.look == OccasionLook.newYearEve
                              ? _Countdown(day: day, style: style)
                              : Text(day.subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: style);
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static IconData iconOf(OccasionLook look) => switch (look) {
    OccasionLook.newYear => Icons.celebration_rounded,
    OccasionLook.newYearEve => Icons.hourglass_top_rounded,
    OccasionLook.holidays => Icons.card_giftcard_rounded,
    OccasionLook.republicDay || OccasionLook.independenceDay => Icons.flag_rounded,
    OccasionLook.valentineRose || OccasionLook.womensDay => Icons.local_florist_rounded,
    OccasionLook.valentinePropose => Icons.diamond_rounded,
    OccasionLook.valentineChocolate => Icons.cookie_rounded,
    OccasionLook.valentineTeddy => Icons.pets_rounded,
    OccasionLook.valentinePromise => Icons.handshake_rounded,
    OccasionLook.valentineHug => Icons.volunteer_activism_rounded,
    OccasionLook.valentineKiss || OccasionLook.valentine => Icons.favorite_rounded,
    OccasionLook.mahalaya => Icons.wb_twilight_rounded,
    OccasionLook.durgaPuja || OccasionLook.bijoya => Icons.temple_hindu_rounded,
    OccasionLook.lamps || OccasionLook.diwali => Icons.local_fire_department_rounded,
    OccasionLook.kaliPuja => Icons.nightlight_round,
    OccasionLook.childrensDay => Icons.child_care_rounded,
    OccasionLook.mensDay => Icons.man_rounded,
    OccasionLook.christmas => Icons.ac_unit_rounded,
  };
}

/// New Year's Eve: the time left to midnight, ticking every second
/// ("2027 in 05:12:30"). At midnight the app moves on to New Year's Day by
/// itself (OccasionService), its fireworks fading in.
///
/// Further than a day from midnight (a debug preview of another year's
/// Eve) it shows the plain "Counting down to …".
class _Countdown extends StatefulWidget {
  const _Countdown({required this.day, required this.style});

  final OccasionDay day;
  final TextStyle? style;

  @override
  State<_Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<_Countdown> {
  Timer? _tick;

  DateTime get _midnight => DateTime(widget.day.date.year + 1);

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  static String _two(int n) => n.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final year = widget.day.date.year + 1;
    final left = _midnight.difference(OccasionService.now());
    final String text;
    if (left > const Duration(days: 1)) {
      text = widget.day.subtitle;
    } else if (left <= Duration.zero) {
      text = 'Happy New Year $year!';
    } else {
      text = '$year in ${_two(left.inHours)}:${_two(left.inMinutes % 60)}:${_two(left.inSeconds % 60)}';
    }
    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      // Fixed-width digits, so the line doesn't jitter as they tick.
      style: widget.style?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
    );
  }
}
