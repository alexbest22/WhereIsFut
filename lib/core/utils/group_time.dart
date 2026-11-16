import 'package:timezone/data/latest_all.dart' as data;
import 'package:timezone/timezone.dart' as tz;

bool _initialized = false;
tz.Location _location(String zone) {
  if (!_initialized) {
    data.initializeTimeZones();
    _initialized = true;
  }
  return tz.getLocation(zone);
}

DateTime inGroupTime(DateTime instant, String zone) =>
    tz.TZDateTime.from(instant, _location(zone));
String groupDate(DateTime date, String zone) {
  final local = inGroupTime(date, zone);
  final day = local.day.toString().padLeft(2, '0');
  final month = local.month.toString().padLeft(2, '0');
  final year = local.year;
  return '$day/$month/$year';
}

String groupTime(DateTime date, String zone) {
  final local = inGroupTime(date, zone);
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '$hour:$minute';
}

String groupDateTime(DateTime date, String zone) {
  final d = groupDate(date, zone);
  final t = groupTime(date, zone);
  return '$d às $t';
}

DateTime parseGroupStart(String date, String time, String zone) {
  final d = RegExp(r'^([0-9]{2})/([0-9]{2})/([0-9]{4})$')
      .firstMatch(date.trim());
  final t = RegExp(r'^([01][0-9]|2[0-3]):([0-5][0-9])$')
      .firstMatch(time.trim());
  if (d == null || t == null) {
    throw const FormatException('Informe data e horário válidos.');
  }
  final day = int.parse(d[1]!);
  final month = int.parse(d[2]!);
  final year = int.parse(d[3]!);
  final hour = int.parse(t[1]!);
  final minute = int.parse(t[2]!);
  final result = tz.TZDateTime(_location(zone), year, month, day, hour, minute);
  if (result.year != year ||
      result.month != month ||
      result.day != day ||
      result.hour != hour ||
      result.minute != minute) {
    throw const FormatException(
      'Esta data ou hora não existe no fuso do grupo.',
    );
  }
  return result.toUtc();
}
