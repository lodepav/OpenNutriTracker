import 'package:opennutritracker/core/data/repository/tracked_day_repository.dart';
import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
// [fork] S617 day-targets: today's row carries the targets every page shows
import 'package:opennutritracker/fork/goal/day_targets.dart';
// [/fork]

class GetTrackedDayUsecase {
  final TrackedDayRepository _trackedDayRepository;

  GetTrackedDayUsecase(this._trackedDayRepository);

  Future<TrackedDayEntity?> getTrackedDay(DateTime day) async {
    // [fork] S617 day-targets: was `return await _trackedDayRepository...`
    final row = await _trackedDayRepository.getTrackedDay(day);
    if (row == null) return null;
    return (await forkShownTrackedDays(this, [row])).single;
    // [/fork]
  }

  Future<List<TrackedDayEntity>> getTrackedDaysByRange(
    DateTime start,
    DateTime end,
  ) {
    // [fork] S617 day-targets: was `return _trackedDayRepository...`
    return _trackedDayRepository
        .getTrackedDayByRange(start, end)
        .then((rows) => forkShownTrackedDays(this, rows));
    // [/fork]
  }
}
