import 'package:flutter/material.dart';

import '../../core/app_services.dart';
import '../../core/occasions/occasions.dart';
import '../../core/theme.dart';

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
                      Text(
                        day.subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Colors.white.withValues(alpha: 0.88),
                          fontWeight: FontWeight.w600,
                        ),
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
