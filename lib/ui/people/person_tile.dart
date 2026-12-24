import 'package:flutter/material.dart';

import '../../app/people_strings.dart';
import '../../app/strings.dart';
import '../../app/theme.dart';
import '../../models/person.dart';
import '../common/initials.dart';
import '../common/status_pill.dart';

/// Một dòng trong danh sách khách.
class PersonTile extends StatelessWidget {
  const PersonTile({
    super.key,
    required this.person,
    required this.now,
    required this.onTap,
  });

  final PersonSummary person;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = person;
    final name = PeopleStrings.nameOf(
      name: p.name,
      email: p.email,
      phone: p.phone,
    );
    final contact = [
      for (final part in [p.phone, p.email])
        if (part != null && part != name) part,
    ].join(' · ');
    final detail = contact.isNotEmpty || name != PeopleStrings.anonymous
        ? contact
        : PeopleStrings.shortId(p.id);
    final facts = [
      if (p.qualified) PeopleStrings.qualified,
      ?PeopleStrings.sourceLabel(p.source),
    ];
    final time = switch (p.lastActivity) {
      null => null,
      final at => AppStrings.elapsed(at, now),
    };
    final muted = theme.colorScheme.onSurfaceVariant;
    return Semantics(
      button: true,
      label: PeopleStrings.rowLabel([
        name,
        detail,
        PeopleStrings.stageLabel(p.stage),
        ...facts,
        ?time,
      ]),
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.md,
            children: [
              PersonAvatar(name: name, seed: p.id),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: AppSpacing.xs,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      spacing: AppSpacing.sm,
                      children: [
                        Expanded(
                          child: Text(
                            name,
                            style: theme.textTheme.titleMedium,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (time != null)
                          Text(
                            time,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: muted,
                            ),
                          ),
                      ],
                    ),
                    if (detail.isNotEmpty)
                      Text(
                        detail,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: muted,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _stage(context),
                        if (facts.isNotEmpty)
                          Text(
                            facts.join(' · '),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: muted,
                            ),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stage(BuildContext context) {
    final colors = AppColors.of(context);
    final color = switch (person.stage) {
      PersonStage.customer => colors.positive,
      PersonStage.lead => Theme.of(context).colorScheme.primary,
      _ => null,
    };
    return StatusPill(
      PeopleStrings.stageLabel(person.stage),
      color: color,
      background: color?.withValues(alpha: .12),
    );
  }
}

/// Chữ cái đầu của tên; chỉ để trang trí.
class PersonAvatar extends StatelessWidget {
  const PersonAvatar({
    super.key,
    required this.name,
    required this.seed,
    this.radius = 24,
  });

  final String name;
  final String seed;
  final double radius;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CircleAvatar(
      radius: radius,
      backgroundColor: AppColors.avatarFor(seed),
      child: Initials(name, radius: radius),
    ),
  );
}
