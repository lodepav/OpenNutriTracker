import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/fork/recents/recents_by_meal.dart';

/// How far back a log lifts a typed result above the catalogue's.
const historyWindowDays = 120;

/// The foods of [results] (a typed search's, ranked) the user logged in
/// [history] over the last [historyWindowDays], most logged first, then
/// most recently logged, then in [results]' order. A food is "the same"
/// by [recentKey]; history that matches no result adds nothing.
List<MealEntity> loggedMatches(
  List<MealEntity> results,
  List<IntakeEntity> history,
  DateTime now,
) {
  final counts = <String, int>{};
  final last = <String, DateTime>{};
  for (final log in history) {
    final age = now.difference(log.dateTime);
    if (age.isNegative || age.inDays >= historyWindowDays) continue;
    final key = recentKey(log);
    if (key.isEmpty) continue;
    counts.update(key, (n) => n + 1, ifAbsent: () => 1);
    if (last[key]?.isAfter(log.dateTime) != true) last[key] = log.dateTime;
  }
  final seen = <String>{};
  final logged = [
    for (final (i, meal) in results.indexed)
      // recentKey's rule, on the result's meal.
      if (meal.code ?? meal.name ?? '' case final key
          when counts.containsKey(key) && seen.add(key))
        (i: i, key: key, meal: meal),
  ];
  logged.sort((a, b) {
    final byCount = counts[b.key]!.compareTo(counts[a.key]!);
    if (byCount != 0) return byCount;
    final byLast = last[b.key]!.compareTo(last[a.key]!);
    return byLast != 0 ? byLast : a.i.compareTo(b.i);
  });
  return [for (final l in logged) l.meal];
}
