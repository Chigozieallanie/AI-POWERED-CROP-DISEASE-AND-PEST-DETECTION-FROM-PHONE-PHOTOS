import 'models.dart';

/// A notification shown on the phone later, even when the app is closed.
class Reminder {
  const Reminder({required this.id, required this.when, required this.title, required this.body, required this.route});
  final int id;
  final DateTime when;
  final String title;
  final String body;

  /// Where tapping the notification opens.
  final String route;
}

/// Days until the farmer is asked to look at a sick crop again.
const followUpDays = 7;

/// Days without a check before the farmer is reminded to check their crops.
const idleDays = 14;

/// Morning, before farmers go to the field.
const reminderHour = 8;

/// One "check your crops" reminder, moved forward by every check.
const idleReminderId = 1;

/// One follow-up per crop; a newer problem replaces the older one.
int followUpReminderId(Crop crop) => 100 + crop.index;

DateTime _morning(DateTime day) => DateTime(day.year, day.month, day.day, reminderHour);

/// The reminders to set after a check. [results] has one result per crop in the check.
List<Reminder> remindersAfterCheck(List<PlantResult> results, DateTime now, {required String Function(String classId) nameOf}) => [
      for (final r in results)
        if ((r.state == VerdictState.problemFound || r.state == VerdictState.weakEvidence) && r.findings.isNotEmpty)
          Reminder(
            id: followUpReminderId(r.crop),
            when: _morning(now.add(const Duration(days: followUpDays))),
            title: 'Check your ${r.crop.label.toLowerCase()} again',
            body: 'Last week: ${nameOf(r.findings.first.classId)}. Photo the same plants to see if it is getting better.',
            route: '/capture',
          ),
      Reminder(
        id: idleReminderId,
        when: _morning(now.add(const Duration(days: idleDays))),
        title: 'Time to check your crops',
        body: 'Photo a few leaves to catch problems early.',
        route: '/capture',
      ),
    ];
