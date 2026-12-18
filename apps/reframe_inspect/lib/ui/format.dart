const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String shortDate(DateTime d) => '${d.day} ${_months[d.month - 1]}';

String longDate(DateTime d) {
  final minute = d.minute.toString().padLeft(2, '0');
  return '${shortDate(d)} ${d.year}, ${d.hour}:$minute';
}

/// "today", "yesterday", "3 days ago", "2 weeks ago", ...
String ago(DateTime d, {DateTime? now}) {
  final days = (now ?? DateTime.now())
      .difference(DateTime(d.year, d.month, d.day))
      .inDays;
  if (days <= 0) return 'today';
  if (days == 1) return 'yesterday';
  if (days < 14) return '$days days ago';
  if (days < 60) return '${days ~/ 7} weeks ago';
  return '${days ~/ 30} months ago';
}

/// "+12%", "-3%", "0%".
String signed(double percent) {
  final rounded = percent.round();
  return rounded > 0 ? '+$rounded%' : '$rounded%';
}
