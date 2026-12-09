import 'package:intl/intl.dart';

class Fmt {
  Fmt._();

  static String n0(num v) => v.toStringAsFixed(0);
  static String n1(num v) => v.toStringAsFixed(1);
  static String signed1(num v) => '${v >= 0 ? '+' : ''}${v.toStringAsFixed(1)}';

  static String dateTime(DateTime d) => DateFormat('EEE, d MMM · h:mm a').format(d);
  static String date(DateTime d) => DateFormat('EEEE, d MMMM yyyy').format(d);
  static String clock(DateTime d) => DateFormat('HH:mm:ss').format(d);

  static String duration(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes % 60;
    if (h == 0) return '$m min';
    return '${h}h ${m.toString().padLeft(2, '0')}m';
  }
}
